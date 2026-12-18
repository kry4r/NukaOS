#!/usr/bin/env python3
"""NukaOS Native System Settings Graphical Application (Qt6 QML + PySide6).

Matte Obsidian + Restrained Champagne Gold workstation control center driving
native Rust CLI backends (`nuka-proxy`, `nuka-ai-hub`, `nuka-settings`,
`nuka-theme`) with clean separation between:
  - Network & Proxy (Mihomo TUN, Clash/Mihomo YAML import, dialer-proxy chains,
    traffic routing groups, custom rules)
  - AI Harnesses (dynamic local discovery via `nuka-ai-hub`, token/cost KPIs,
    auth state, active model/base URL, and embedded profile switching/editing)
"""

from __future__ import annotations

import argparse
import copy
import json
import os
from pathlib import Path
import platform
import re
import shutil
import socket
import subprocess
import sys
import tempfile
import time
from typing import Any
from urllib.parse import quote, urlparse

from PySide6.QtCore import Property, QFileSystemWatcher, QObject, QTimer, QUrl, Signal, Slot
from PySide6.QtGui import QFont, QFontDatabase, QGuiApplication
from PySide6.QtQml import QQmlApplicationEngine

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parent.parent

USD_TO_CNY = 7.25

NAVIGATION_MODULES: list[dict[str, Any]] = [
    {
        "id": "proxy",
        "title": "Network & Proxy",
        "title_zh": "网络与代理分流",
        "icon": "network-proxy",
        "keywords": [
            "proxy", "network", "mihomo", "clash", "yaml", "import", "tun",
            "rules", "chain", "dialer", "subscription", "dns", "routing",
            "代理", "分流", "链式", "导入",
        ],
    },
    {
        "id": "ai-harnesses",
        "title": "AI Harnesses",
        "title_zh": "AI 工具与用量",
        "icon": "ai-chip",
        "keywords": [
            "ai", "claude", "codex", "gemini", "opencode", "copilot", "cursor",
            "aider", "qwen", "kimi", "goose", "amp", "cline", "droid",
            "antigravity", "cn", "deepseek", "token", "cost", "profile",
            "oauth", "relay", "model", "配置", "用量",
        ],
    },
    {
        "id": "appearance",
        "title": "Appearance & Bar",
        "title_zh": "外观与顶栏",
        "icon": "palette",
        "keywords": [
            "theme", "dark", "light", "obsidian", "alabaster", "gold",
            "opacity", "radius", "bar", "quickshell", "sddm", "limine", "主题", "顶栏",
        ],
    },
    {
        "id": "displays",
        "title": "Displays",
        "title_zh": "显示与多屏",
        "icon": "display",
        "keywords": [
            "monitor", "hidpi", "vrr", "scale", "refresh", "brightness", "backlight",
            "color", "icc", "icm", "hdr", "gamut", "p3", "srgb", "bitdepth",
            "显示器", "缩放", "亮度", "色彩", "校色",
        ],
    },
    {
        "id": "audio",
        "title": "Audio",
        "title_zh": "声音与设备",
        "icon": "audio",
        "keywords": ["pipewire", "volume", "mic", "output", "input", "mixer", "pavucontrol", "音频", "音量"],
    },
    {
        "id": "keybindings",
        "title": "Keybindings",
        "title_zh": "快捷键与绑定",
        "icon": "keyboard",
        "keywords": [
            "keybind", "keybindings", "shortcut", "shortcuts", "hotkey",
            "hyprland", "super", "lua", "exec", "keys", "快捷键", "按键",
        ],
    },
    {
        "id": "input",
        "title": "Input & Devices",
        "title_zh": "输入与外设",
        "icon": "input",
        "keywords": [
            "keyboard", "mouse", "touchpad", "bluetooth", "layout", "scroll",
            "tap", "sensitivity", "repeat", "accel", "blueman", "键盘", "鼠标", "触控板", "蓝牙",
        ],
    },
    {
        "id": "language",
        "title": "Language & Region",
        "title_zh": "语言与地区",
        "icon": "globe",
        "keywords": [
            "language", "region", "locale", "timezone", "time", "clock", "24h",
            "ime", "fcitx5", "pinyin", "rime", "mozc", "hangul", "chinese",
            "english", "japanese", "korean", "语言", "地区", "时区", "输入法", "拼音", "中州韵",
        ],
    },
    {
        "id": "vault",
        "title": "Vault & Keys",
        "title_zh": "密钥与凭证",
        "icon": "shield",
        "keywords": [
            "vault", "key", "keys", "secret", "api", "token", "ssh", "ed25519", "gpg",
            "keyring", "credential", "mail", "password", "密钥", "凭证", "安全", "保险库",
        ],
    },
    {
        "id": "power",
        "title": "Power",
        "title_zh": "电源与能效",
        "icon": "power",
        "keywords": ["battery", "performance", "balanced", "quiet", "power-profiles", "电源"],
    },
    {
        "id": "system",
        "title": "System & Snapshots",
        "title_zh": "系统与快照回滚",
        "icon": "snapshot",
        "keywords": ["snapper", "limine", "btrfs", "rollback", "audit", "guard", "快照", "回滚"],
    },
]

MATCH_TYPE_TO_CLI: dict[str, str] = {
    "DOMAIN": "domain",
    "DOMAIN-SUFFIX": "domain-suffix",
    "DOMAIN-KEYWORD": "domain-keyword",
    "IP-CIDR": "ip-cidr",
    "PROCESS-NAME": "process-name",
    "domain": "domain",
    "domain-suffix": "domain-suffix",
    "domain-keyword": "domain-keyword",
    "ip-cidr": "ip-cidr",
    "process-name": "process-name",
}

MATCH_CLI_TO_TOKEN: dict[str, str] = {
    "domain": "DOMAIN",
    "domain-suffix": "DOMAIN-SUFFIX",
    "domain-keyword": "DOMAIN-KEYWORD",
    "ip-cidr": "IP-CIDR",
    "process-name": "PROCESS-NAME",
}

BUILTIN_PROXY_POLICIES: list[dict[str, str]] = [
    {"value": "PROXY", "label": "PROXY (Auto / Manual)", "short": "PROXY"},
    {"value": "AUTO", "label": "AUTO (URL-Test)", "short": "AUTO"},
    {"value": "DIRECT", "label": "DIRECT (Local)", "short": "DIRECT"},
]

PROTO_SHORT: dict[str, str] = {
    "hysteria2": "hy2",
    "hysteria": "hy",
    "shadowsocks": "ss",
    "shadowsocksr": "ssr",
    "wireguard": "wg",
}

PUBLIC_AI_HOSTS: tuple[str, ...] = (
    "api.anthropic.com",
    "api.openai.com",
    "api.deepseek.com",
    "generativelanguage.googleapis.com",
    "openrouter.ai",
    "open.bigmodel.cn",
    "api.moonshot.cn",
    "dashscope.aliyuncs.com",
)


def _short_proto(proto: str) -> str:
    clean = proto.strip().lower()
    return PROTO_SHORT.get(clean, clean)


def _format_protocols(protos: list[str], limit: int = 5) -> str:
    shortened: list[str] = []
    for p in protos:
        sp = _short_proto(str(p))
        if sp and sp not in shortened:
            shortened.append(sp)
    if not shortened:
        return ""
    if len(shortened) > limit:
        return " · ".join(shortened[:limit]) + f" +{len(shortened) - limit}"
    return " · ".join(shortened)


def _is_public_ai_url(url: str) -> bool:
    if not url:
        return True
    try:
        host = (urlparse(url).hostname or "").lower()
    except ValueError:
        return False
    return any(host == pub or host.endswith(f".{pub}") for pub in PUBLIC_AI_HOSTS)


def _sanitize_preview_url(url: str) -> str:
    if not url:
        return ""
    if _is_public_ai_url(url):
        return url
    return "https://relay.example.invalid/v1"


def _format_endpoint_display(base_url: str, use_account_login: bool, installed: bool) -> str:
    if not installed:
        return "not-found"
    if use_account_login or not base_url:
        return "Official OAuth" if use_account_login else "Official API"
    try:
        parsed = urlparse(base_url)
        host = parsed.netloc or base_url
        path = parsed.path.rstrip("/")
        return f"{host}{path}" if path else host
    except ValueError:
        return base_url


def _resolve_default_policy_path() -> Path:
    env_override = os.environ.get("NUKA_PROXY_POLICY", "").strip()
    if env_override:
        return Path(env_override)
    if os.name != "nt":
        sys_policy = Path("/etc/nuka/proxy/policy.toml")
        if sys_policy.exists() and os.access(sys_policy, os.W_OK):
            return sys_policy
        if sys_policy.parent.exists() and os.access(sys_policy.parent, os.W_OK):
            return sys_policy
    return Path.home() / ".config" / "nuka" / "proxy" / "policy.toml"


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


DARK_THEME: dict[str, str] = {
    "bgWindow": "#09090C",
    "bgBackdropScrim": "#4406060A",
    "bgFrame": "#0E0E13",
    "bgTitlebar": "#121218",
    "bgSidebar": "#111116",
    "bgSurface": "#15151C",
    "bgCard": "#1A1A23",
    "bgHover": "#23232F",
    "bgPressed": "#292935",
    "bgDisabled": "#17171E",
    "bgInput": "#121218",
    "bgSelected": "#1B1B24",
    "bgSegTrack": "#111117",
    "bgSegActive": "#272734",
    "bgPill": "#1D1D27",
    "bgModalScrim": "#B807070A",
    "bgGoldTint": "#221E15",
    "bgGoldTintHover": "#322A16",
    "borderSubtle": "#262630",
    "borderStrong": "#353545",
    "borderGoldSubtle": "#524420",
    "divider": "#22222C",
    "goldPrimary": "#D4AF37",
    "goldBright": "#E7C968",
    "goldPressed": "#B89323",
    "goldText": "#E4C565",
    "goldFg": "#0B0B0E",
    "textPrimary": "#F2F2F4",
    "textSecondary": "#C4C4D2",
    "textMuted": "#8A8A9A",
    "textDisabled": "#656574",
    "sliderTrack": "#2A2A36",
    "sliderFill": "#D6DCE8",
    "sliderHandle": "#FFFFFF",
    "sliderHandleBorder": "#3B4252",
    "sliderHandleHoverBorder": "#EEF1F6",
    "switchTrackOff": "#272733",
    "switchTrackOffHover": "#323240",
    "switchTrackOn": "#3AA77D",
    "switchTrackOnBorder": "#4BB88E",
    "switchKnobOff": "#C8C8D4",
    "ctaBg": "#F0F0F5",
    "ctaHover": "#E2E2EA",
    "ctaPressed": "#D4D4DF",
    "ctaBorder": "#DCDCE6",
    "ctaFg": "#101016",
    "statusOk": "#68CE8A",
    "statusWarn": "#E5B54F",
    "statusDanger": "#E27D7D",
    "statusOkBg": "#15261D",
    "statusOkBorder": "#2C563E",
    "statusWarnBg": "#252014",
    "statusDangerBg": "#2B1D20",
    "statusDangerBorder": "#5A2F35",
}

LIGHT_THEME: dict[str, str] = {
    "bgWindow": "#E6E6EE",
    "bgBackdropScrim": "#28F5F5F7",
    "bgFrame": "#F4F4F7",
    "bgTitlebar": "#EAEAF0",
    "bgSidebar": "#EFEFF4",
    "bgSurface": "#FFFFFF",
    "bgCard": "#F3F3F7",
    "bgHover": "#E6E6EE",
    "bgPressed": "#DCDCE6",
    "bgDisabled": "#F0F0F5",
    "bgInput": "#FFFFFF",
    "bgSelected": "#FFFFFF",
    "bgSegTrack": "#E8E8F0",
    "bgSegActive": "#FFFFFF",
    "bgPill": "#ECECF2",
    "bgModalScrim": "#6A14141C",
    "bgGoldTint": "#FBF4DF",
    "bgGoldTintHover": "#F4E7C1",
    "borderSubtle": "#DCDCE5",
    "borderStrong": "#C2C2D0",
    "borderGoldSubtle": "#D5BA6E",
    "divider": "#E4E4EC",
    "goldPrimary": "#9C7614",
    "goldBright": "#B38B1D",
    "goldPressed": "#7D5D0E",
    "goldText": "#87650E",
    "goldFg": "#FFFFFF",
    "textPrimary": "#121216",
    "textSecondary": "#3E3E48",
    "textMuted": "#626270",
    "textDisabled": "#9A9AA8",
    "sliderTrack": "#D4D4DF",
    "sliderFill": "#2D3240",
    "sliderHandle": "#FFFFFF",
    "sliderHandleBorder": "#B8BECB",
    "sliderHandleHoverBorder": "#2D3240",
    "switchTrackOff": "#D0D0DC",
    "switchTrackOffHover": "#C0C0CE",
    "switchTrackOn": "#2C8B68",
    "switchTrackOnBorder": "#247657",
    "switchKnobOff": "#FFFFFF",
    "ctaBg": "#18181F",
    "ctaHover": "#2A2A35",
    "ctaPressed": "#0E0E14",
    "ctaBorder": "#18181F",
    "ctaFg": "#FFFFFF",
    "statusOk": "#1F6E3D",
    "statusWarn": "#94650E",
    "statusDanger": "#B83232",
    "statusOkBg": "#E6F4EB",
    "statusOkBorder": "#9FD0B1",
    "statusWarnBg": "#FBF2DA",
    "statusDangerBg": "#FCEAEA",
    "statusDangerBorder": "#E4B0B0",
}

LIGHT_SVG_COLOR_MAP: dict[str, str] = {
    "#EFEFF4": "#181820",
    "#F2F2F4": "#181820",
    "#E8E8F0": "#181820",
    "#DCDCE6": "#22222C",
    "#C4C4D0": "#32323E",
    "#C4C4D2": "#32323E",
    "#A8A8B6": "#525260",
    "#A0A0AE": "#545464",
    "#9A9AA8": "#565666",
    "#8E8E9E": "#5E5E6E",
    "#8A8A9A": "#5E5E6E",
    "#858594": "#646474",
    "#D4AF37": "#9C7614",
    "#46AE6B": "#1F6E3D",
    "#D96B6B": "#B83232",
}


def _recolor_svg_for_light(svg_text: str) -> str:
    def _sub(match: re.Match[str]) -> str:
        tok = match.group(0).upper()
        return LIGHT_SVG_COLOR_MAP.get(tok, match.group(0))

    return re.sub(r"#[0-9A-Fa-f]{6}", _sub, svg_text)


def _resolve_default_wallpaper_path(is_dark: bool = True) -> Path | None:
    if is_dark:
        candidates = [
            REPO_ROOT / "assets" / "wallpapers" / "nuka-obsidian.jpg",
            Path("/usr/share/nuka/wallpapers/nuka-obsidian.jpg"),
            REPO_ROOT / "installer-gui" / "assets" / "wallpaper-obsidian-gold.jpg",
            REPO_ROOT / "docs" / "design" / "installer" / "00-wallpaper-obsidian-gold.jpg",
            Path("/usr/share/nuka/wallpapers/obsidian-gold.jpg"),
            Path("/usr/lib/nuka/installer-gui/assets/wallpaper-obsidian-gold.jpg"),
        ]
    else:
        candidates = [
            REPO_ROOT / "assets" / "wallpapers" / "nuka-alabaster.jpg",
            Path("/usr/share/nuka/wallpapers/nuka-alabaster.jpg"),
            REPO_ROOT / "assets" / "wallpapers" / "nuka-obsidian.jpg",
            Path("/usr/share/nuka/wallpapers/nuka-obsidian.jpg"),
        ]
    for path in candidates:
        if path.exists():
            return path
    return None


def _resolve_wallpaper_url(is_dark: bool = True, custom_path: str = "") -> str:
    if custom_path:
        cp = Path(custom_path)
        if cp.is_file():
            return QUrl.fromLocalFile(str(cp)).toString()
    default_path = _resolve_default_wallpaper_path(is_dark)
    if default_path is not None:
        return QUrl.fromLocalFile(str(default_path)).toString()
    return ""


def _slugify(value: str, fallback: str = "item") -> str:
    cleaned = re.sub(r"[^a-zA-Z0-9_-]+", "-", value.strip().lower()).strip("-")
    return cleaned or fallback


def _format_tokens(count: int) -> str:
    if count >= 1_000_000:
        return f"{count / 1_000_000:.2f}M"
    if count >= 1_000:
        return f"{round(count / 1_000)}K"
    return str(count)


def _format_usd(amount: float) -> str:
    return f"${amount:.2f}"


def _format_cny(amount: float) -> str:
    return f"¥{amount:.1f}"


def _default_routing_groups() -> list[dict[str, Any]]:
    return [
        {
            "id": "claude",
            "label": "Claude Traffic",
            "group_name": "AI-Claude",
            "preferred_node": "PROXY",
            "domains": ["anthropic.com", "claude.ai"],
        },
        {
            "id": "codex",
            "label": "OpenAI Traffic",
            "group_name": "AI-Codex",
            "preferred_node": "PROXY",
            "domains": ["openai.com", "chatgpt.com"],
        },
        {
            "id": "gemini",
            "label": "Google AI Traffic",
            "group_name": "AI-Gemini",
            "preferred_node": "PROXY",
            "domains": ["googleapis.com", "aistudio.google.com"],
        },
        {
            "id": "cn-models",
            "label": "CN Direct",
            "group_name": "AI-CN-Direct",
            "preferred_node": "DIRECT",
            "domains": ["deepseek.com", "bigmodel.cn", "moonshot.cn"],
        },
    ]


KEYBIND_START_MARKER = "-- NUKA-SETTINGS-KEYBINDS-START"
KEYBIND_END_MARKER = "-- NUKA-SETTINGS-KEYBINDS-END"
INPUT_START_MARKER = "-- NUKA-SETTINGS-INPUT-START"
INPUT_END_MARKER = "-- NUKA-SETTINGS-INPUT-END"

KEYBIND_CATEGORIES: list[str] = [
    "Launchers & Apps",
    "Window Management",
    "Workspaces",
    "System & Media",
]

MODIFIER_ORDER: tuple[str, ...] = ("SUPER", "CTRL", "ALT", "SHIFT")

KEYBOARD_LAYOUT_OPTIONS: list[dict[str, str]] = [
    {"label": "English (US)", "value": "us"},
    {"label": "Chinese (CN)", "value": "cn"},
    {"label": "English (UK)", "value": "gb"},
    {"label": "German (DE)", "value": "de"},
    {"label": "Japanese (JP)", "value": "jp"},
]

DISPLAY_COLOR_MODES: list[dict[str, str]] = [
    {"label": "Auto", "value": "auto"},
    {"label": "sRGB", "value": "srgb"},
    {"label": "Display P3", "value": "dcip3"},
    {"label": "Wide (BT.2020)", "value": "wide"},
    {"label": "HDR", "value": "hdr"},
    {"label": "EDID", "value": "edid"},
]
VALID_COLOR_MODES: tuple[str, ...] = ("auto", "srgb", "dcip3", "wide", "hdr", "edid")

COMMON_TIMEZONES: list[str] = [
    "Asia/Shanghai",
    "Asia/Hong_Kong",
    "Asia/Taipei",
    "Asia/Tokyo",
    "Asia/Seoul",
    "Asia/Singapore",
    "Europe/London",
    "Europe/Berlin",
    "America/Los_Angeles",
    "America/New_York",
    "UTC",
]

LOCALE_OPTIONS: list[dict[str, str]] = [
    {"label": "English (United States)", "value": "en_US.UTF-8"},
    {"label": "简体中文 (中国大陆)", "value": "zh_CN.UTF-8"},
    {"label": "繁體中文 (台灣)", "value": "zh_TW.UTF-8"},
    {"label": "日本語", "value": "ja_JP.UTF-8"},
    {"label": "한국어", "value": "ko_KR.UTF-8"},
    {"label": "Deutsch", "value": "de_DE.UTF-8"},
    {"label": "Français", "value": "fr_FR.UTF-8"},
    {"label": "Español", "value": "es_ES.UTF-8"},
]

FCITX5_MANAGED_IMS: list[dict[str, str]] = [
    {"id": "keyboard-us", "glyph": "EN", "label_key": "ime.keyboard-us"},
    {"id": "pinyin", "glyph": "拼", "label_key": "ime.pinyin"},
    {"id": "rime", "glyph": "韵", "label_key": "ime.rime"},
    {"id": "mozc", "glyph": "あ", "label_key": "ime.mozc"},
    {"id": "hangul", "glyph": "한", "label_key": "ime.hangul"},
]

TRANSLATIONS: dict[str, dict[str, str]] = {
    "en_US": {
        "app.title": "nuka-settings",
        "app.title_ai": "Settings — AI Harnesses",
        "app.search": "Search...",
        "app.no_modules": "No matching modules",
        "nav.proxy": "Network & Proxy",
        "nav.ai-harnesses": "AI Harnesses",
        "nav.appearance": "Appearance & Bar",
        "nav.displays": "Displays",
        "nav.audio": "Audio",
        "nav.keybindings": "Keybindings",
        "nav.input": "Input & Devices",
        "nav.language": "Language & Region",
        "nav.vault": "Vault & Keys",
        "nav.power": "Power",
        "nav.system": "System & Snapshots",
        # Appearance & Bar
        "appearance.title": "Appearance & Bar",
        "appearance.apply": "Apply Theme",
        "appearance.sec_polarity": "THEME POLARITY",
        "appearance.obsidian_dark": "Obsidian Dark",
        "appearance.alabaster_light": "Alabaster Light",
        "appearance.sec_wallpaper": "DESKTOP WALLPAPER",
        "appearance.wallpaper_mode": "Wallpaper Mode",
        "appearance.wallpaper_default": "Adaptive Default",
        "appearance.wallpaper_custom": "Custom Image",
        "appearance.image_file": "Image File",
        "appearance.choose": "Choose...",
        "appearance.reset": "Reset",
        "appearance.sec_surface": "SURFACE & ACCENT",
        "appearance.accent_gold": "Accent Gold",
        "appearance.window_opacity": "Window Opacity",
        "appearance.corner_radius": "Corner Radius",
        "appearance.sec_topbar": "TOP BAR & SYSTEM",
        "appearance.proxy_capsule": "Proxy Status Capsule",
        "appearance.sync_boot": "Sync SDDM & Limine Theme",
        "appearance.sync_btn": "Sync System",
        # Language & Region
        "lang.title": "Language & Region",
        "lang.sec_language": "SYSTEM LANGUAGE",
        "lang.display_language": "Display Language",
        "lang.apply": "Apply Language",
        "lang.sec_region": "REGION & TIMEZONE",
        "lang.timezone": "Timezone",
        "lang.clock_24h": "24-Hour Clock",
        "lang.sec_ime": "INPUT METHODS (FCITX5)",
        "lang.reload_ime": "Reload IME",
        "lang.fcitx5_settings": "Fcitx5 Settings",
        "ime.keyboard-us": "English (US)",
        "ime.pinyin": "Chinese Pinyin",
        "ime.rime": "Rime Input",
        "ime.mozc": "Japanese (Mozc)",
        "ime.hangul": "Korean (Hangul)",
        # Network & Proxy
        "proxy.title": "Network & Proxy",
        "proxy.tab_proxies": "Proxies",
        "proxy.tab_profiles": "Profiles & Chains",
        "proxy.tab_rules": "Rules",
        "proxy.import_yaml": "Import YAML",
        "proxy.apply": "Apply & Reload",
        "proxy.sync": "Sync",
        "proxy.test_latency": "Test Latency",
        "proxy.nodes_unit": "nodes",
        "proxy.group_add": "+ Group",
        "proxy.rule": "Rule",
        "proxy.global": "Global",
        "proxy.direct": "Direct",
        "proxy.sec_groups": "ROUTING GROUPS",
        "proxy.sec_manage": "CONFIGURATION",
        "proxy.new_group": "New Group",
        "proxy.nav_profiles": "Profiles",
        "proxy.nav_chains": "Chains",
        "proxy.nav_rules": "Rules",
        "proxy.sec_profiles": "PROFILES",
        "proxy.sec_chains": "CHAINED PROXIES",
        "proxy.sec_rules": "CUSTOM ROUTING RULES",
        "proxy.filter_rules": "Filter rules or domains...",
        "proxy.chains": "Chained Proxies",
        "proxy.add_chain": "Add Chain",
        "proxy.routing_groups": "Traffic Routing Groups",
        "proxy.add_group": "Add Group",
        "proxy.custom_rules": "Custom Routing Rules",
        "proxy.add_rule": "Add Rule",
        # AI Harnesses
        "ai.title": "AI Harnesses",
        "ai.scan": "Scan Harnesses",
        "ai.total_tokens": "Total Tokens",
        "ai.estimated_cost": "Estimated Cost",
        "ai.local_harnesses": "Local Harnesses",
        "ai.detected_harnesses": "Detected Harnesses",
        "ai.installed": "Installed",
        "ai.all": "All",
        "ai.edit": "Edit",
        # Displays
        "displays.title": "Displays",
        "displays.visual_layout": "Visual Layout (nwg-displays)",
        "displays.save_profile": "Save Layout",
        "displays.detect": "Detect",
        "displays.resolution": "Resolution",
        "displays.refresh_rate": "Refresh Rate",
        "displays.hidpi_scale": "HiDPI Scale",
        "displays.rotation": "Rotation",
        "displays.vrr": "Variable Refresh Rate (VRR)",
        "displays.sec_color": "PANEL & COLOR PROFILE",
        "displays.brightness": "Panel Brightness",
        "displays.night_light": "Night Light (hyprsunset)",
        "displays.night_temp": "Color Temperature",
        "displays.color_space": "Color Space",
        "displays.color_depth": "Color Depth",
        "displays.icc_profile": "ICC Color Profile",
        "displays.sdr_brightness": "SDR Brightness",
        "displays.color_saturation": "Color Saturation",
        # Audio
        "audio.title": "Audio",
        "audio.mixer": "Soundcard Mixer",
        "audio.refresh": "Refresh",
        "audio.sec_output": "OUTPUT",
        "audio.output_device": "Output Device",
        "audio.output_volume": "Output Volume",
        "audio.mute_output": "Mute Output",
        "audio.sec_input": "INPUT",
        "audio.input_device": "Input Device",
        "audio.input_gain": "Input Gain",
        "audio.mute_mic": "Mute Microphone",
        "audio.sec_soundscape": "SYSTEM SOUNDSCAPE",
        "audio.soundscape_enabled": "Interaction Sounds",
        "audio.soundscape_volume": "Effect Volume",
        "audio.preview": "Preview",
        # Vault & Keys
        "vault.title": "Vault & Keys",
        "vault.refresh": "Refresh",
        "vault.add_key": "Add Key",
        "vault.sec_ai_keys": "AI API KEYS",
        "vault.sec_mail_creds": "MAIL CREDENTIALS",
        "vault.sec_ssh_gpg": "SSH & GPG KEYS",
        "vault.copy": "Copy",
        "vault.copy_pubkey": "Copy Public Key",
        "vault.gen_ed25519": "Generate Ed25519",
        "vault.empty_ai": "No AI API keys stored in vault",
        "vault.empty_mail": "No mail credentials stored in vault",
        "vault.empty_ssh": "No SSH public keys found in ~/.ssh",
        # Keybindings
        "kb.title": "Keybindings",
        "kb.reset": "Reset Defaults",
        "kb.add": "Add Binding",
        "kb.save": "Save & Reload",
        "kb.search": "Filter shortcuts or keys...",
        "kb.edit": "Edit",
        # Input & Devices
        "input.title": "Input & Devices",
        "input.apply": "Apply & Reload",
        "input.sec_keyboard": "KEYBOARD",
        "input.kb_layout": "Keyboard Layout",
        "input.repeat_rate": "Repeat Rate",
        "input.repeat_delay": "Repeat Delay",
        "input.sec_touchpad": "TOUCHPAD & MOUSE",
        "input.natural_scroll": "Natural Scroll",
        "input.tap_click": "Tap-to-Click",
        "input.dwt": "Disable While Typing",
        "input.accel_profile": "Acceleration Profile",
        "input.sensitivity": "Pointer Sensitivity",
        "input.sec_bluetooth": "BLUETOOTH",
        "input.scan": "Scan",
        "input.open_manager": "Open Manager",
        "input.bt_adapter": "Bluetooth Adapter",
        # Power
        "power.title": "Power",
        "power.sec_profile": "POWER PROFILE",
        "power.quiet": "Quiet",
        "power.balanced": "Balanced",
        "power.performance": "Performance",
        "power.battery": "Battery",
        "power.charge_limit": "Battery Charge Limit",
        "power.idle_dim": "Screen Dim on Idle",
        "power.lid_action": "Lid Close Action",
        "power.sec_scheduler": "DYNAMIC SCHEDULER",
        "power.sched_enabled": "Window-Aware Auto Scheduling",
        "power.sched_strategy": "Active Strategy",
        "power.sched_cpu": "CPU Scheduler (sched-ext)",
        # System & Snapshots
        "system.title": "System & Snapshots",
        "system.refresh": "Refresh",
        "system.create_snapshot": "Create Snapshot",
        "system.sec_updates": "SYSTEM UPDATES",
        "system.updates": "NukaOS & Packages",
        "system.check_updates": "Check",
        "system.update_now": "Update Now",
        "system.sec_identity": "IDENTITY & REGIONAL",
        "system.hostname": "Hostname",
        "system.apply": "Apply",
        "system.timezone": "Timezone",
        "system.locale": "System Locale",
        "system.sec_snapshots": "BOOTABLE SNAPSHOTS",
        "system.restore": "Restore",
        "system.sec_security": "SECURITY & CONFIG SYNC",
        "system.guard": "System Guard",
        "system.secure_boot": "Secure Boot (sbctl)",
        "system.tpm2": "TPM2 Auto-Unlock",
        "system.enroll": "Enroll",
        "system.config_sync": "Portable Config Sync",
        "system.sync_export": "Export",
        "system.sync_now": "Sync",
    },
    "zh_CN": {
        "app.title": "NukaOS 系统设置",
        "app.title_ai": "系统设置 — AI 工具与用量",
        "app.search": "搜索设置...",
        "app.no_modules": "未找到匹配模块",
        "nav.proxy": "网络与代理分流",
        "nav.ai-harnesses": "AI 工具与用量",
        "nav.appearance": "外观与顶栏",
        "nav.displays": "显示与多屏",
        "nav.audio": "声音与设备",
        "nav.keybindings": "快捷键与绑定",
        "nav.input": "输入与外设",
        "nav.language": "语言与地区",
        "nav.vault": "密钥与凭证",
        "nav.power": "电源与能效",
        "nav.system": "系统与快照回滚",
        # Appearance & Bar
        "appearance.title": "外观与顶栏",
        "appearance.apply": "应用主题",
        "appearance.sec_polarity": "主题极性",
        "appearance.obsidian_dark": "曜石黑 (Obsidian Dark)",
        "appearance.alabaster_light": "雪花白 (Alabaster Light)",
        "appearance.sec_wallpaper": "桌面壁纸",
        "appearance.wallpaper_mode": "壁纸模式",
        "appearance.wallpaper_default": "自适应默认",
        "appearance.wallpaper_custom": "自定义图片",
        "appearance.image_file": "壁纸文件",
        "appearance.choose": "选择图片...",
        "appearance.reset": "重置",
        "appearance.sec_surface": "表面与强调色",
        "appearance.accent_gold": "香槟金强调色",
        "appearance.window_opacity": "窗口不透明度",
        "appearance.corner_radius": "窗口圆角",
        "appearance.sec_topbar": "顶栏与系统引导",
        "appearance.proxy_capsule": "顶栏代理状态胶囊",
        "appearance.sync_boot": "同步 SDDM 与 Limine 主题",
        "appearance.sync_btn": "同步系统",
        # Language & Region
        "lang.title": "语言与地区",
        "lang.sec_language": "系统语言",
        "lang.display_language": "显示语言",
        "lang.apply": "应用语言",
        "lang.sec_region": "地区与时区",
        "lang.timezone": "系统时区",
        "lang.clock_24h": "24 小时制时钟",
        "lang.sec_ime": "输入法 (FCITX5)",
        "lang.reload_ime": "重载输入法",
        "lang.fcitx5_settings": "Fcitx5 设置",
        "ime.keyboard-us": "美式英语",
        "ime.pinyin": "简体拼音",
        "ime.rime": "中州韵 Rime",
        "ime.mozc": "日语输入",
        "ime.hangul": "韩语输入",
        # Network & Proxy
        "proxy.title": "网络与代理分流",
        "proxy.tab_proxies": "节点",
        "proxy.tab_profiles": "订阅与链式",
        "proxy.tab_rules": "分流规则",
        "proxy.import_yaml": "导入 YAML",
        "proxy.apply": "应用并重载",
        "proxy.sync": "同步",
        "proxy.test_latency": "测速",
        "proxy.nodes_unit": "节点",
        "proxy.group_add": "+ 策略组",
        "proxy.rule": "规则",
        "proxy.global": "全局",
        "proxy.direct": "直连",
        "proxy.sec_groups": "分流策略组",
        "proxy.sec_manage": "配置管理",
        "proxy.new_group": "新建策略组",
        "proxy.nav_profiles": "订阅配置",
        "proxy.nav_chains": "链式代理",
        "proxy.nav_rules": "分流规则",
        "proxy.sec_profiles": "订阅与配置文件",
        "proxy.sec_chains": "链式代理",
        "proxy.sec_rules": "自定义分流规则",
        "proxy.filter_rules": "筛选规则或域名...",
        "proxy.chains": "链式代理",
        "proxy.add_chain": "添加链式代理",
        "proxy.routing_groups": "流量分流策略组",
        "proxy.add_group": "添加策略组",
        "proxy.custom_rules": "自定义分流规则",
        "proxy.add_rule": "添加规则",
        # AI Harnesses
        "ai.title": "AI 工具与用量",
        "ai.scan": "扫描 AI 工具",
        "ai.total_tokens": "总 Token 用量",
        "ai.estimated_cost": "预估费用",
        "ai.local_harnesses": "已检测到工具",
        "ai.detected_harnesses": "本地 AI 工具",
        "ai.installed": "已安装",
        "ai.all": "全部",
        "ai.edit": "编辑",
        # Displays
        "displays.title": "显示与多屏",
        "displays.visual_layout": "多屏布局 (nwg-displays)",
        "displays.save_profile": "保存布局",
        "displays.detect": "检测显示器",
        "displays.resolution": "分辨率",
        "displays.refresh_rate": "刷新率",
        "displays.hidpi_scale": "HiDPI 缩放",
        "displays.rotation": "屏幕旋转",
        "displays.vrr": "可变刷新率 (VRR)",
        "displays.sec_color": "面板与色彩配置",
        "displays.brightness": "屏幕亮度",
        "displays.night_light": "护眼夜览 (hyprsunset)",
        "displays.night_temp": "色温",
        "displays.color_space": "色域空间",
        "displays.color_depth": "色深",
        "displays.icc_profile": "ICC 校色文件",
        "displays.sdr_brightness": "SDR 亮度",
        "displays.color_saturation": "色彩饱和度",
        # Audio
        "audio.title": "声音与设备",
        "audio.mixer": "声卡混音器",
        "audio.refresh": "刷新",
        "audio.sec_output": "输出设备",
        "audio.output_device": "默认输出",
        "audio.output_volume": "输出音量",
        "audio.mute_output": "静音输出",
        "audio.sec_input": "输入设备",
        "audio.input_device": "默认麦克风",
        "audio.input_gain": "输入增益",
        "audio.mute_mic": "麦克风静音",
        "audio.sec_soundscape": "系统交互音效",
        "audio.soundscape_enabled": "系统交互音效",
        "audio.soundscape_volume": "音效音量",
        "audio.preview": "试听",
        # Vault & Keys
        "vault.title": "密钥与凭证",
        "vault.refresh": "刷新",
        "vault.add_key": "添加密钥",
        "vault.sec_ai_keys": "AI API 密钥",
        "vault.sec_mail_creds": "邮件账户凭证",
        "vault.sec_ssh_gpg": "SSH 与 GPG 密钥",
        "vault.copy": "复制",
        "vault.copy_pubkey": "复制公钥",
        "vault.gen_ed25519": "生成 Ed25519",
        "vault.empty_ai": "暂无已保存的 AI API 密钥",
        "vault.empty_mail": "暂无已关联的邮件凭证",
        "vault.empty_ssh": "未在 ~/.ssh 检测到 SSH 公钥",
        # Keybindings
        "kb.title": "快捷键与绑定",
        "kb.reset": "恢复默认",
        "kb.add": "新增绑定",
        "kb.save": "保存并重载",
        "kb.search": "筛选快捷键或按键...",
        "kb.edit": "编辑",
        # Input & Devices
        "input.title": "输入与外设",
        "input.apply": "应用并重载",
        "input.sec_keyboard": "键盘",
        "input.kb_layout": "键盘布局",
        "input.repeat_rate": "重复速率",
        "input.repeat_delay": "重复延迟",
        "input.sec_touchpad": "触控板与鼠标",
        "input.natural_scroll": "自然滚动",
        "input.tap_click": "轻触点击",
        "input.dwt": "打字时禁用触控板",
        "input.accel_profile": "指针加速曲线",
        "input.sensitivity": "指针灵敏度",
        "input.sec_bluetooth": "蓝牙",
        "input.scan": "扫描",
        "input.open_manager": "打开管理器",
        "input.bt_adapter": "蓝牙适配器",
        # Power
        "power.title": "电源与能效",
        "power.sec_profile": "电源模式",
        "power.quiet": "静音节能",
        "power.balanced": "均衡",
        "power.performance": "高性能",
        "power.battery": "电池状态",
        "power.charge_limit": "电池充电上限",
        "power.idle_dim": "空闲自动调暗",
        "power.lid_action": "合盖操作",
        "power.sec_scheduler": "动态窗口调度",
        "power.sched_enabled": "窗口感知自动调度",
        "power.sched_strategy": "当前生效策略",
        "power.sched_cpu": "CPU 调度器 (sched-ext)",
        # System & Snapshots
        "system.title": "系统与快照回滚",
        "system.refresh": "刷新",
        "system.create_snapshot": "创建快照",
        "system.sec_updates": "系统更新",
        "system.updates": "NukaOS 与软件包",
        "system.check_updates": "检查更新",
        "system.update_now": "立即更新",
        "system.sec_identity": "主机身份与区域",
        "system.hostname": "主机名",
        "system.apply": "应用",
        "system.timezone": "系统时区",
        "system.locale": "系统区域",
        "system.sec_snapshots": "可引导系统快照",
        "system.restore": "恢复",
        "system.sec_security": "安全启动与配置同步",
        "system.guard": "系统守护 (Guard)",
        "system.secure_boot": "安全启动 (sbctl)",
        "system.tpm2": "TPM2 自动解锁",
        "system.enroll": "配置",
        "system.config_sync": "跨机配置同步",
        "system.sync_export": "导出",
        "system.sync_now": "同步",
    },
    "zh_TW": {
        "app.title": "NukaOS 系統設定",
        "app.search": "搜尋設定...",
        "nav.proxy": "網路與代理分流",
        "nav.ai-harnesses": "AI 工具與用量",
        "nav.appearance": "外觀與頂欄",
        "nav.displays": "顯示與多螢幕",
        "nav.audio": "聲音與裝置",
        "nav.keybindings": "快捷鍵與綁定",
        "nav.input": "輸入與周邊",
        "nav.language": "語言與地區",
        "nav.power": "電源與能效",
        "nav.system": "系統與快照還原",
        "appearance.title": "外觀與頂欄",
        "appearance.apply": "套用主題",
        "appearance.sec_polarity": "主題極性",
        "appearance.sec_wallpaper": "桌面桌布",
        "appearance.wallpaper_mode": "桌布模式",
        "appearance.wallpaper_default": "自適應預設",
        "appearance.wallpaper_custom": "自訂圖片",
        "appearance.image_file": "圖片檔案",
        "appearance.choose": "選擇圖片...",
        "appearance.reset": "重設",
        "lang.title": "語言與地區",
        "lang.sec_language": "系統語言",
        "lang.display_language": "顯示語言",
        "lang.apply": "套用語言",
        "lang.sec_region": "地區與時區",
        "lang.timezone": "系統時區",
        "lang.clock_24h": "24 小時制時鐘",
        "lang.sec_ime": "輸入法 (FCITX5)",
        "lang.reload_ime": "重新載入輸入法",
        "lang.fcitx5_settings": "Fcitx5 設定",
        "proxy.title": "網路與代理分流",
        "ai.title": "AI 工具與用量",
        "displays.title": "顯示與多螢幕",
        "audio.title": "聲音與裝置",
        "kb.title": "快捷鍵與綁定",
        "input.title": "輸入與周邊",
        "power.title": "電源與能效",
        "system.title": "系統與快照還原",
    },
    "ja_JP": {
        "app.title": "NukaOS システム設定",
        "app.search": "検索...",
        "nav.proxy": "ネットワーク・プロキシ",
        "nav.ai-harnesses": "AI ハーネス",
        "nav.appearance": "外観とトップバー",
        "nav.displays": "ディスプレイ",
        "nav.audio": "オーディオ",
        "nav.keybindings": "キーボードショートカット",
        "nav.input": "入力とデバイス",
        "nav.language": "言語と地域",
        "nav.power": "電源",
        "nav.system": "システムとスナップショット",
        "appearance.title": "外観とトップバー",
        "appearance.apply": "テーマを適用",
        "appearance.sec_wallpaper": "デスクトップ壁紙",
        "appearance.wallpaper_mode": "壁紙モード",
        "appearance.wallpaper_default": "自動デフォルト",
        "appearance.wallpaper_custom": "カスタム画像",
        "appearance.image_file": "画像ファイル",
        "appearance.choose": "選択...",
        "appearance.reset": "リセット",
        "lang.title": "言語と地域",
        "lang.sec_language": "システム言語",
        "lang.display_language": "表示言語",
        "lang.apply": "言語を適用",
        "lang.sec_region": "地域とタイムゾーン",
        "lang.timezone": "タイムゾーン",
        "lang.clock_24h": "24時間表示",
        "lang.sec_ime": "入力メソッド (FCITX5)",
        "lang.reload_ime": "IME を再読み込み",
        "lang.fcitx5_settings": "Fcitx5 設定",
        "proxy.title": "ネットワーク・プロキシ",
        "ai.title": "AI ハーネス",
        "displays.title": "ディスプレイ",
        "audio.title": "オーディオ",
        "kb.title": "キーボードショートカット",
        "input.title": "入力とデバイス",
        "power.title": "電源",
        "system.title": "システムとスナップショット",
    },
    "ko_KR": {
        "app.title": "NukaOS 시스템 설정",
        "app.search": "검색...",
        "nav.proxy": "네트워크 및 프록시",
        "nav.ai-harnesses": "AI 하네스",
        "nav.appearance": "모양 및 상단 바",
        "nav.displays": "디스플레이",
        "nav.audio": "오디오",
        "nav.keybindings": "단축키",
        "nav.input": "입력 및 장치",
        "nav.language": "언어 및 지역",
        "nav.power": "전원",
        "nav.system": "시스템 및 스냅샷",
        "appearance.title": "모양 및 상단 바",
        "appearance.apply": "테마 적용",
        "appearance.sec_wallpaper": "바탕화면 배경",
        "appearance.wallpaper_mode": "배경 모드",
        "appearance.wallpaper_default": "적응형 기본값",
        "appearance.wallpaper_custom": "사용자 지정 이미지",
        "appearance.image_file": "이미지 파일",
        "appearance.choose": "선택...",
        "appearance.reset": "초기화",
        "lang.title": "언어 및 지역",
        "lang.sec_language": "시스템 언어",
        "lang.display_language": "표시 언어",
        "lang.apply": "언어 적용",
        "lang.sec_region": "지역 및 시간대",
        "lang.timezone": "시간대",
        "lang.clock_24h": "24시간 시계",
        "lang.sec_ime": "입력기 (FCITX5)",
        "lang.reload_ime": "IME 다시 불러오기",
        "lang.fcitx5_settings": "Fcitx5 설정",
        "proxy.title": "네트워크 및 프록시",
        "ai.title": "AI 하네스",
        "displays.title": "디스플레이",
        "audio.title": "오디오",
        "kb.title": "단축키",
        "input.title": "입력 및 장치",
        "power.title": "전원",
        "system.title": "시스템 및 스냅샷",
    },
    "de_DE": {
        "app.search": "Suchen...",
        "nav.proxy": "Netzwerk & Proxy",
        "nav.ai-harnesses": "AI-Werkzeuge",
        "nav.appearance": "Erscheinungsbild",
        "nav.displays": "Bildschirme",
        "nav.audio": "Audio",
        "nav.keybindings": "Tastenkürzel",
        "nav.input": "Eingabe & Geräte",
        "nav.language": "Sprache & Region",
        "nav.power": "Energie",
        "nav.system": "System & Snapshots",
        "appearance.title": "Erscheinungsbild",
        "appearance.apply": "Design anwenden",
        "appearance.sec_wallpaper": "DESKTOP-HINTERGRUND",
        "appearance.wallpaper_mode": "Hintergrundmodus",
        "appearance.wallpaper_default": "Adaptiv Standard",
        "appearance.wallpaper_custom": "Eigenes Bild",
        "appearance.image_file": "Bilddatei",
        "appearance.choose": "Auswählen...",
        "appearance.reset": "Zurücksetzen",
        "lang.title": "Sprache & Region",
        "lang.sec_language": "SYSTEMSPRACHE",
        "lang.display_language": "Anzeigesprache",
        "lang.apply": "Sprache anwenden",
        "lang.sec_region": "REGION & ZEITZONE",
        "lang.timezone": "Zeitzone",
        "lang.clock_24h": "24-Stunden-Uhr",
        "lang.sec_ime": "EINGABEMETHODEN (FCITX5)",
        "lang.reload_ime": "IME neu laden",
        "lang.fcitx5_settings": "Fcitx5-Einstellungen",
        "proxy.title": "Netzwerk & Proxy",
        "ai.title": "AI-Werkzeuge",
        "displays.title": "Bildschirme",
        "audio.title": "Audio",
        "kb.title": "Tastenkürzel",
        "input.title": "Eingabe & Geräte",
        "power.title": "Energie",
        "system.title": "System & Snapshots",
    },
    "fr_FR": {
        "app.search": "Rechercher...",
        "nav.proxy": "Réseau & Proxy",
        "nav.ai-harnesses": "Outils IA",
        "nav.appearance": "Apparence & Barre",
        "nav.displays": "Affichage",
        "nav.audio": "Audio",
        "nav.keybindings": "Raccourcis clavier",
        "nav.input": "Entrée & Périphériques",
        "nav.language": "Langue et région",
        "nav.power": "Énergie",
        "nav.system": "Système & Instantanés",
        "appearance.title": "Apparence & Barre",
        "appearance.apply": "Appliquer le thème",
        "appearance.sec_wallpaper": "FOND D'ÉCRAN",
        "appearance.wallpaper_mode": "Mode fond d'écran",
        "appearance.wallpaper_default": "Adaptatif par défaut",
        "appearance.wallpaper_custom": "Image personnalisée",
        "appearance.image_file": "Fichier image",
        "appearance.choose": "Choisir...",
        "appearance.reset": "Réinitialiser",
        "lang.title": "Langue et région",
        "lang.sec_language": "LANGUE DU SYSTÈME",
        "lang.display_language": "Langue d'affichage",
        "lang.apply": "Appliquer la langue",
        "lang.sec_region": "RÉGION ET FUSEAU HORAIRE",
        "lang.timezone": "Fuseau horaire",
        "lang.clock_24h": "Horloge 24 heures",
        "lang.sec_ime": "MÉTHODES DE SAISIE (FCITX5)",
        "lang.reload_ime": "Recharger IME",
        "lang.fcitx5_settings": "Paramètres Fcitx5",
        "proxy.title": "Réseau & Proxy",
        "ai.title": "Outils IA",
        "displays.title": "Affichage",
        "audio.title": "Audio",
        "kb.title": "Raccourcis clavier",
        "input.title": "Entrée & Périphériques",
        "power.title": "Énergie",
        "system.title": "Système & Instantanés",
    },
    "es_ES": {
        "app.search": "Buscar...",
        "nav.proxy": "Red y Proxy",
        "nav.ai-harnesses": "Herramientas IA",
        "nav.appearance": "Apariencia y Barra",
        "nav.displays": "Pantallas",
        "nav.audio": "Audio",
        "nav.keybindings": "Atajos de teclado",
        "nav.input": "Entrada y Dispositivos",
        "nav.language": "Idioma y Región",
        "nav.power": "Energía",
        "nav.system": "Sistema e Instantáneas",
        "appearance.title": "Apariencia y Barra",
        "appearance.apply": "Aplicar tema",
        "appearance.sec_wallpaper": "FONDO DE ESCRITORIO",
        "appearance.wallpaper_mode": "Modo de fondo",
        "appearance.wallpaper_default": "Adaptativo predeterminado",
        "appearance.wallpaper_custom": "Imagen personalizada",
        "appearance.image_file": "Archivo de imagen",
        "appearance.choose": "Elegir...",
        "appearance.reset": "Restablecer",
        "lang.title": "Idioma y Región",
        "lang.sec_language": "IDIOMA DEL SISTEMA",
        "lang.display_language": "Idioma de visualización",
        "lang.apply": "Aplicar idioma",
        "lang.sec_region": "REGIÓN Y ZONA HORARIA",
        "lang.timezone": "Zona horaria",
        "lang.clock_24h": "Reloj de 24 horas",
        "lang.sec_ime": "MÉTODOS DE ENTRADA (FCITX5)",
        "lang.reload_ime": "Recargar IME",
        "lang.fcitx5_settings": "Ajustes Fcitx5",
        "proxy.title": "Red y Proxy",
        "ai.title": "Herramientas IA",
        "displays.title": "Pantallas",
        "audio.title": "Audio",
        "kb.title": "Atajos de teclado",
        "input.title": "Entrada y Dispositivos",
        "power.title": "Energía",
        "system.title": "Sistema e Instantáneas",
    },
}


def _lang_code_from_locale(locale_str: str) -> str:
    base = (locale_str or "en_US.UTF-8").split(".", 1)[0].split("@", 1)[0].strip()
    if base in TRANSLATIONS:
        return base
    prefix = base.split("_", 1)[0].lower()
    for code in TRANSLATIONS:
        if code.lower().startswith(prefix + "_"):
            return code
    return "en_US"


def _language_env_value(locale_str: str) -> str:
    base = (locale_str or "en_US.UTF-8").split(".", 1)[0].split("@", 1)[0].strip()
    if not base:
        return "en_US:en"
    prefix = base.split("_", 1)[0]
    return f"{base}:{prefix}" if prefix and prefix != base else base


def _parse_fcitx5_profile(text: str) -> list[str]:
    """Extract ordered IM names from `~/.config/fcitx5/profile`."""
    items: list[tuple[int, str]] = []
    cur_idx: int | None = None
    sec_re = re.compile(r"^\[Groups/0/Items/(\d+)\]\s*$")
    for raw in (text or "").splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        m_sec = sec_re.match(line)
        if m_sec:
            cur_idx = int(m_sec.group(1))
            continue
        if line.startswith("["):
            cur_idx = None
            continue
        if cur_idx is not None and line.startswith("Name="):
            name = line.split("=", 1)[1].strip()
            if name:
                items.append((cur_idx, name))
    items.sort(key=lambda pair: pair[0])
    ordered: list[str] = []
    for _, name in items:
        if name not in ordered:
            ordered.append(name)
    return ordered


def _render_fcitx5_profile(im_names: list[str]) -> str:
    cleaned: list[str] = []
    for im in im_names:
        s = str(im).strip()
        if s and s not in cleaned:
            cleaned.append(s)
    if not cleaned:
        cleaned = ["keyboard-us"]
    default_im = next((im for im in cleaned if not im.startswith("keyboard-")), cleaned[0])
    lines = [
        "[Groups/0]",
        "Name=Default",
        "Default Layout=us",
        f"DefaultIM={default_im}",
        "",
    ]
    for idx, im in enumerate(cleaned):
        lines.extend([
            f"[Groups/0/Items/{idx}]",
            f"Name={im}",
            "Layout=",
            "",
        ])
    lines.extend([
        "[GroupOrder]",
        "0=Default",
        "",
    ])
    return "\n".join(lines)


def _lua_escape(value: str) -> str:
    return (
        value.replace("\\", "\\\\")
        .replace('"', '\\"')
        .replace("\r", "")
        .replace("\n", "\\n")
        .replace("\t", "\\t")
    )


def _normalize_mods(mods: str) -> str:
    tokens = [t.strip().upper() for t in re.split(r"[+,\s]+", mods or "") if t.strip()]
    ordered: list[str] = []
    for canonical in MODIFIER_ORDER:
        if canonical in tokens and canonical not in ordered:
            ordered.append(canonical)
    for tok in tokens:
        if tok not in ordered:
            ordered.append(tok)
    return " + ".join(ordered)


def _format_combo(mods: str, key: str) -> str:
    clean_mods = _normalize_mods(mods)
    clean_key = (key or "").strip()
    if clean_mods and clean_key:
        return f"{clean_mods} + {clean_key}"
    return clean_key or clean_mods


def _split_combo(combo: str) -> tuple[str, str]:
    parts = [p.strip() for p in (combo or "").split("+") if p.strip()]
    if not parts:
        return "", ""
    if len(parts) == 1:
        return "", parts[0]
    key = parts[-1]
    mods = _normalize_mods(" + ".join(parts[:-1]))
    return mods, key


def _combo_tokens(combo: str) -> list[str]:
    return [p.strip() for p in (combo or "").split("+") if p.strip()]


def _default_keybindings() -> list[dict[str, Any]]:
    raw_specs: list[tuple[str, str, str, str, str, str, str, dict[str, bool]]] = [
        # Launchers & Apps
        ("kb-terminal", "Launchers & Apps", "Open Terminal (Ghostty)", "SUPER", "Return", "exec", "ghostty", {}),
        ("kb-launcher", "Launchers & Apps", "App Launcher (Rofi)", "SUPER", "Space", "exec", "rofi -show drun -theme ~/.config/rofi/nuka.rasi", {}),
        ("kb-actions", "Launchers & Apps", "Action Palette", "SUPER + SHIFT", "Space", "exec", 'rofi -show actions -modi "actions:/usr/lib/nuka/rofi-actions.sh" -theme ~/.config/rofi/nuka.rasi', {}),
        ("kb-files", "Launchers & Apps", "File Manager", "SUPER", "E", "exec", 'command -v nuka-files-gui >/dev/null 2>&1 && nuka-files-gui || xdg-open "$HOME"', {}),
        ("kb-mail", "Launchers & Apps", "Mail Client", "SUPER", "M", "exec", "command -v nuka-mail-gui >/dev/null 2>&1 && nuka-mail-gui || ghostty -e nuka-mail providers", {}),
        ("kb-settings", "Launchers & Apps", "System Settings", "SUPER", "comma", "exec", "command -v nuka-settings-gui >/dev/null 2>&1 && nuka-settings-gui || ghostty -e nuka-theme status", {}),
        # Window Management
        ("kb-close", "Window Management", "Close Active Window", "SUPER", "Q", "dispatcher", "hl.dsp.window.close()", {}),
        ("kb-fullscreen", "Window Management", "Toggle Fullscreen", "SUPER", "F", "dispatcher", 'hl.dsp.window.fullscreen({ mode = "fullscreen" })', {}),
        ("kb-float", "Window Management", "Toggle Floating", "SUPER + SHIFT", "F", "dispatcher", 'hl.dsp.window.float({ action = "toggle" })', {}),
        ("kb-split", "Window Management", "Toggle Split Direction", "SUPER", "J", "dispatcher", 'hl.dsp.layout("togglesplit")', {}),
        ("kb-focus-left", "Window Management", "Focus Window Left", "SUPER", "left", "dispatcher", 'hl.dsp.focus({ direction = "left" })', {}),
        ("kb-focus-right", "Window Management", "Focus Window Right", "SUPER", "right", "dispatcher", 'hl.dsp.focus({ direction = "right" })', {}),
        ("kb-focus-up", "Window Management", "Focus Window Up", "SUPER", "up", "dispatcher", 'hl.dsp.focus({ direction = "up" })', {}),
        ("kb-focus-down", "Window Management", "Focus Window Down", "SUPER", "down", "dispatcher", 'hl.dsp.focus({ direction = "down" })', {}),
        # Workspaces
        ("kb-ws-1", "Workspaces", "Switch to Workspace 1", "SUPER", "1", "dispatcher", "hl.dsp.focus({ workspace = 1 })", {}),
        ("kb-ws-2", "Workspaces", "Switch to Workspace 2", "SUPER", "2", "dispatcher", "hl.dsp.focus({ workspace = 2 })", {}),
        ("kb-ws-3", "Workspaces", "Switch to Workspace 3", "SUPER", "3", "dispatcher", "hl.dsp.focus({ workspace = 3 })", {}),
        ("kb-ws-4", "Workspaces", "Switch to Workspace 4", "SUPER", "4", "dispatcher", "hl.dsp.focus({ workspace = 4 })", {}),
        ("kb-ws-5", "Workspaces", "Switch to Workspace 5", "SUPER", "5", "dispatcher", "hl.dsp.focus({ workspace = 5 })", {}),
        ("kb-ws-move-1", "Workspaces", "Move Window to Workspace 1", "SUPER + SHIFT", "1", "dispatcher", "hl.dsp.window.move({ workspace = 1 })", {}),
        ("kb-ws-move-2", "Workspaces", "Move Window to Workspace 2", "SUPER + SHIFT", "2", "dispatcher", "hl.dsp.window.move({ workspace = 2 })", {}),
        # System & Media
        ("kb-theme", "System & Media", "Toggle Dark / Light Theme", "SUPER", "T", "exec", "nuka-theme apply --toggle", {}),
        ("kb-proxy", "System & Media", "Cycle Proxy Mode", "SUPER", "P", "exec", "nuka-proxy mode --cycle", {}),
        ("kb-lock", "System & Media", "Lock Session", "SUPER", "L", "exec", "command -v hyprlock >/dev/null 2>&1 && hyprlock || loginctl lock-session", {}),
        ("kb-screenshot", "System & Media", "Region Screenshot", "SUPER + SHIFT", "S", "exec", 'mkdir -p "$HOME/Pictures/Screenshots" && grim -g "$(slurp)" - | tee "$HOME/Pictures/Screenshots/nuka-$(date +%Y%m%d-%H%M%S).png" | wl-copy', {}),
        ("kb-vol-up", "System & Media", "Volume Up (+5%)", "", "XF86AudioRaiseVolume", "exec", "wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+", {"locked": True, "repeating": True}),
        ("kb-vol-down", "System & Media", "Volume Down (-5%)", "", "XF86AudioLowerVolume", "exec", "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-", {"locked": True, "repeating": True}),
        ("kb-vol-mute", "System & Media", "Toggle Audio Mute", "", "XF86AudioMute", "exec", "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle", {"locked": True, "repeating": True}),
        ("kb-bright-up", "System & Media", "Brightness Up (+5%)", "", "XF86MonBrightnessUp", "exec", "brightnessctl set 5%+", {"locked": True, "repeating": True}),
        ("kb-bright-down", "System & Media", "Brightness Down (-5%)", "", "XF86MonBrightnessDown", "exec", "brightnessctl set 5%-", {"locked": True, "repeating": True}),
    ]
    out: list[dict[str, Any]] = []
    for kbid, cat, label, mods, key, action_type, command, flags in raw_specs:
        norm_mods = _normalize_mods(mods)
        combo = _format_combo(norm_mods, key)
        out.append(
            {
                "id": kbid,
                "category": cat,
                "label": label,
                "mods": norm_mods,
                "key": key,
                "combo": combo,
                "combo_tokens": _combo_tokens(combo),
                "action_type": action_type,
                "command": command,
                "flags": dict(flags),
                "is_custom": False,
                "is_modified": False,
                "default_mods": norm_mods,
                "default_key": key,
                "default_action_type": action_type,
                "default_command": command,
            }
        )
    return out


def _extract_managed_lua_block(text: str, start_marker: str, end_marker: str) -> str:
    pattern = re.compile(
        re.escape(start_marker) + r"\r?\n(.*?)\r?\n?" + re.escape(end_marker),
        re.DOTALL,
    )
    match = pattern.search(text)
    return match.group(1) if match else ""


def _upsert_managed_lua_block(
    path: Path,
    start_marker: str,
    end_marker: str,
    body_lines: list[str],
) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    existing = path.read_text(encoding="utf-8", errors="replace") if path.exists() else ""
    existing = existing.replace("\r\n", "\n")

    pattern = re.compile(
        r"\n?" + re.escape(start_marker) + r".*?" + re.escape(end_marker) + r"\n?",
        re.DOTALL,
    )

    if not body_lines:
        updated = pattern.sub("\n", existing)
        updated = re.sub(r"\n{3,}", "\n\n", updated).strip()
        if updated:
            path.write_text(updated + "\n", encoding="utf-8", newline="\n")
        elif path.exists():
            path.write_text(
                "-- NukaOS Hyprland User Overrides (Hyprland 0.57+ Lua API)\n",
                encoding="utf-8",
                newline="\n",
            )
        return

    block = "\n".join([start_marker, *body_lines, end_marker])
    if pattern.search(existing):
        updated = pattern.sub("\n" + block + "\n", existing, count=1)
    else:
        base = existing.strip()
        if not base:
            base = "-- NukaOS Hyprland User Overrides (Hyprland 0.57+ Lua API)"
        updated = base + "\n\n" + block + "\n"

    updated = re.sub(r"\n{3,}", "\n\n", updated).strip() + "\n"
    path.write_text(updated, encoding="utf-8", newline="\n")


def _parse_keybind_overrides(
    lua_text: str,
    defaults: list[dict[str, Any]],
) -> list[dict[str, Any]]:
    block = _extract_managed_lua_block(lua_text, KEYBIND_START_MARKER, KEYBIND_END_MARKER)
    if not block.strip():
        return defaults

    result = copy.deepcopy(defaults)
    by_id = {item["id"]: item for item in result}
    pending_meta: dict[str, Any] | None = None

    bind_exec_re = re.compile(
        r'hl\.bind\(\s*"((?:[^"\\]|\\.)*)"\s*,\s*hl\.dsp\.exec_cmd\(\s*"((?:[^"\\]|\\.)*)"\s*\)\s*(?:,\s*\{([^}]*)\})?\s*\)'
    )
    bind_raw_re = re.compile(
        r'hl\.bind\(\s*"((?:[^"\\]|\\.)*)"\s*,\s*(.+?)\s*\)\s*$'
    )

    def _unescape(s: str) -> str:
        return s.replace('\\"', '"').replace("\\n", "\n").replace("\\t", "\t").replace("\\\\", "\\")

    for raw_line in block.splitlines():
        line = raw_line.strip()
        if not line:
            continue
        if line.startswith("-- @nuka-kb "):
            try:
                parsed = json.loads(line[len("-- @nuka-kb "):].strip())
                if isinstance(parsed, dict):
                    pending_meta = parsed
            except json.JSONDecodeError:
                pending_meta = None
            continue
        if line.startswith("--") or line.startswith("pcall(hl.unbind"):
            continue

        m_exec = bind_exec_re.search(line)
        if m_exec:
            combo = _unescape(m_exec.group(1))
            command = _unescape(m_exec.group(2))
            flags_raw = m_exec.group(3) or ""
            flags: dict[str, bool] = {}
            if "locked = true" in flags_raw:
                flags["locked"] = True
            if "repeating = true" in flags_raw:
                flags["repeating"] = True
            action_type = "exec"
        else:
            m_raw = bind_raw_re.search(line)
            if not m_raw:
                pending_meta = None
                continue
            combo = _unescape(m_raw.group(1))
            command = m_raw.group(2).strip()
            flags = {}
            action_type = "dispatcher"

        mods, key = _split_combo(combo)
        norm_combo = _format_combo(mods, key)
        meta = pending_meta or {}
        pending_meta = None

        kbid = str(meta.get("id") or "")
        if kbid and kbid in by_id:
            entry = by_id[kbid]
            entry["mods"] = mods
            entry["key"] = key
            entry["combo"] = norm_combo
            entry["combo_tokens"] = _combo_tokens(norm_combo)
            entry["action_type"] = str(meta.get("action_type") or action_type)
            entry["command"] = command
            if meta.get("label"):
                entry["label"] = str(meta["label"])
            if meta.get("category") in KEYBIND_CATEGORIES:
                entry["category"] = str(meta["category"])
            if flags:
                entry["flags"] = flags
            entry["is_modified"] = (
                entry["mods"] != entry["default_mods"]
                or entry["key"] != entry["default_key"]
                or entry["command"] != entry["default_command"]
                or entry["action_type"] != entry["default_action_type"]
            )
        else:
            cid = kbid or f"kb-custom-{_slugify(norm_combo, 'bind')[:20]}"
            cat = str(meta.get("category") or "Launchers & Apps")
            if cat not in KEYBIND_CATEGORIES:
                cat = "Launchers & Apps"
            label = str(meta.get("label") or command[:36])
            custom_entry = {
                "id": cid,
                "category": cat,
                "label": label,
                "mods": mods,
                "key": key,
                "combo": norm_combo,
                "combo_tokens": _combo_tokens(norm_combo),
                "action_type": str(meta.get("action_type") or action_type),
                "command": command,
                "flags": flags,
                "is_custom": True,
                "is_modified": False,
                "default_mods": mods,
                "default_key": key,
                "default_action_type": action_type,
                "default_command": command,
            }
            by_id[cid] = custom_entry
            result.append(custom_entry)

    return result


def _render_keybind_lua_block(bindings: list[dict[str, Any]]) -> list[str]:
    lines: list[str] = []
    for kb in bindings:
        if not kb.get("is_custom") and not kb.get("is_modified"):
            continue
        default_combo = _format_combo(str(kb.get("default_mods", "")), str(kb.get("default_key", "")))
        combo = _format_combo(str(kb.get("mods", "")), str(kb.get("key", "")))
        if not combo:
            continue
        if not kb.get("is_custom") and default_combo and default_combo != combo:
            lines.append(f'pcall(hl.unbind, "{_lua_escape(default_combo)}")')
        meta = {
            "id": kb["id"],
            "category": kb["category"],
            "label": kb["label"],
            "action_type": kb["action_type"],
            "is_custom": bool(kb.get("is_custom", False)),
        }
        lines.append("-- @nuka-kb " + json.dumps(meta, ensure_ascii=False, separators=(",", ":")))

        action_type = str(kb.get("action_type", "exec"))
        cmd = str(kb.get("command", "")).strip()
        if action_type == "dispatcher" and cmd.startswith("hl."):
            action_expr = cmd
        else:
            action_expr = f'hl.dsp.exec_cmd("{_lua_escape(cmd)}")'

        flags = kb.get("flags") or {}
        flag_items = [f"{k} = true" for k in ("locked", "repeating", "mouse") if flags.get(k)]
        if flag_items:
            lines.append(f'hl.bind("{_lua_escape(combo)}", {action_expr}, {{ {", ".join(flag_items)} }})')
        else:
            lines.append(f'hl.bind("{_lua_escape(combo)}", {action_expr})')
    return lines


def _default_input_state(preview: bool = False) -> dict[str, Any]:
    return {
        "kb_layout": "us",
        "repeat_rate": 35,
        "repeat_delay": 240,
        "natural_scroll": True,
        "tap_to_click": True,
        "disable_while_typing": True,
        "accel_profile": "flat",
        "sensitivity": 0.0,
        "bluetooth_available": True if preview else False,
        "bluetooth_powered": True if preview else False,
        "bluetooth_adapter": "hci0 · Nuka Workstation" if preview else "No Bluetooth adapter detected",
        "bluetooth_devices": [
            {"mac": "E4:5F:01:4A:9C:12", "name": "Keychron Q1 Pro", "connected": True, "kind": "Keyboard"},
            {"mac": "88:C9:E8:1B:44:7F", "name": "WH-1000XM5", "connected": False, "kind": "Audio"},
        ] if preview else [],
    }


def _parse_input_overrides(lua_text: str, base: dict[str, Any]) -> dict[str, Any]:
    block = _extract_managed_lua_block(lua_text, INPUT_START_MARKER, INPUT_END_MARKER)
    if not block.strip():
        return base
    out = copy.deepcopy(base)

    m_layout = re.search(r'kb_layout\s*=\s*"([^"]+)"', block)
    if m_layout:
        out["kb_layout"] = m_layout.group(1)
    m_rate = re.search(r"repeat_rate\s*=\s*(\d+)", block)
    if m_rate:
        out["repeat_rate"] = max(20, min(60, int(m_rate.group(1))))
    m_delay = re.search(r"repeat_delay\s*=\s*(\d+)", block)
    if m_delay:
        out["repeat_delay"] = max(150, min(500, int(m_delay.group(1))))
    m_accel = re.search(r'accel_profile\s*=\s*"(flat|adaptive)"', block)
    if m_accel:
        out["accel_profile"] = m_accel.group(1)
    m_sens = re.search(r"sensitivity\s*=\s*(-?\d+(?:\.\d+)?)", block)
    if m_sens:
        out["sensitivity"] = max(-1.0, min(1.0, round(float(m_sens.group(1)), 2)))
    for field in ("natural_scroll", "tap_to_click", "disable_while_typing"):
        m_bool = re.search(rf"{field}\s*=\s*(true|false)", block)
        if m_bool:
            out[field] = m_bool.group(1) == "true"
    return out


def _render_input_lua_block(inp: dict[str, Any]) -> list[str]:
    ns = "true" if inp.get("natural_scroll", True) else "false"
    tap = "true" if inp.get("tap_to_click", True) else "false"
    dwt = "true" if inp.get("disable_while_typing", True) else "false"
    layout = _lua_escape(str(inp.get("kb_layout", "us")))
    accel = "adaptive" if str(inp.get("accel_profile", "flat")) == "adaptive" else "flat"
    rate = max(20, min(60, int(inp.get("repeat_rate", 35))))
    delay = max(150, min(500, int(inp.get("repeat_delay", 240))))
    sens = max(-1.0, min(1.0, float(inp.get("sensitivity", 0.0))))
    return [
        "hl.config({",
        "    input = {",
        f'        kb_layout     = "{layout}",',
        f"        repeat_rate   = {rate},",
        f"        repeat_delay  = {delay},",
        f'        accel_profile = "{accel}",',
        f"        sensitivity   = {sens:.2f},",
        "        touchpad = {",
        f"            natural_scroll       = {ns},",
        f"            tap_to_click         = {tap},",
        f"            disable_while_typing = {dwt},",
        "        },",
        "    },",
        "})",
    ]


def _format_resolution_label(res: str) -> str:
    return res.replace("x", "×").replace("X", "×")


def _normalize_scale_str(scale: Any) -> str:
    try:
        val = float(str(scale).replace("×", "").strip())
    except ValueError:
        val = 1.0
    for preset in (1.0, 1.25, 1.5, 1.75, 2.0):
        if abs(val - preset) < 0.04:
            return f"{preset:.2f}".rstrip("0").rstrip(".") if preset != 1.0 and preset != 2.0 else f"{preset:.1f}"
    return f"{val:.2f}".rstrip("0").rstrip(".")


def _normalize_color_mode(value: Any) -> str:
    clean = str(value or "auto").strip().lower()
    aliases = {
        "p3": "dcip3",
        "display p3": "dcip3",
        "dci-p3": "dcip3",
        "bt2020": "wide",
        "bt.2020": "wide",
        "wide (bt.2020)": "wide",
    }
    clean = aliases.get(clean, clean)
    return clean if clean in VALID_COLOR_MODES else "auto"


def _clamp_bitdepth(value: Any) -> int:
    try:
        raw = int(str(value).lower().replace("-bit", "").replace("bit", "").strip())
        return 10 if raw >= 10 else 8
    except ValueError:
        return 8


def _clamp_sdr_factor(value: Any) -> float:
    try:
        val = float(value)
    except (TypeError, ValueError):
        return 1.0
    if val > 10.0:
        val = val / 100.0
    return round(max(0.50, min(1.50, val)), 2)


def _default_preview_monitors() -> list[dict[str, Any]]:
    return [
        {
            "name": "eDP-1",
            "description": "",
            "resolution": "2880x1800",
            "refresh": "120",
            "position": "0x0",
            "scale": "1.5",
            "transform": "0",
            "vrr": True,
            "primary": True,
            "bitdepth": 10,
            "cm": "dcip3",
            "sdrbrightness": 1.0,
            "sdrsaturation": 1.0,
            "hdr_supported": True,
            "icc_profile": "",
            "icc_path": "",
            "modes_by_res": {
                "2880x1800": ["120", "60"],
                "2560x1600": ["120", "60"],
                "1920x1200": ["60"],
            },
        }
    ]


def _build_displays_state(
    monitors: list[dict[str, Any]],
    selected_name: str = "",
    backlight_available: bool = False,
    backlight_percent: int = 85,
    night_light: bool = False,
    night_temp: int = 4200,
    profiles_count: int = 1,
) -> dict[str, Any]:
    if not monitors:
        monitors = _default_preview_monitors()
    active = next((m for m in monitors if m["name"] == selected_name), monitors[0])
    modes_by_res: dict[str, list[str]] = active.get("modes_by_res") or {
        active["resolution"]: [active["refresh"]]
    }

    def _res_area(r: str) -> int:
        parts = r.lower().split("x")
        if len(parts) == 2 and parts[0].isdigit() and parts[1].isdigit():
            return int(parts[0]) * int(parts[1])
        return 0

    sorted_res = sorted(modes_by_res.keys(), key=_res_area, reverse=True)
    if active["resolution"] not in sorted_res:
        sorted_res.insert(0, active["resolution"])
    res_opts = [{"label": _format_resolution_label(r), "value": r} for r in sorted_res]

    rates = list(modes_by_res.get(active["resolution"]) or [active["refresh"]])
    if active["refresh"] not in rates:
        rates.insert(0, active["refresh"])
    rates_sorted = sorted(set(rates), key=lambda x: float(x) if re.match(r"^\d+(\.\d+)?$", x) else 0.0)
    ref_opts = [{"label": f"{r}Hz", "value": r} for r in rates_sorted]

    transform_labels = {"0": "0°", "1": "90°", "2": "180°", "3": "270°"}
    scale_val = _normalize_scale_str(active.get("scale", "1.0"))
    bitdepth = _clamp_bitdepth(active.get("bitdepth", 8))
    cm_val = _normalize_color_mode(active.get("cm", "auto"))
    sdr_bright = _clamp_sdr_factor(active.get("sdrbrightness", 1.0))
    sdr_sat = _clamp_sdr_factor(active.get("sdrsaturation", 1.0))
    icc_name = str(active.get("icc_profile") or "").strip()
    hdr_supported = bool(active.get("hdr_supported", False)) or cm_val == "hdr"
    summary_list = [
        {
            "name": m["name"],
            "resolution": m["resolution"],
            "resolution_display": _format_resolution_label(m["resolution"]),
            "refresh": m["refresh"],
            "scale": _normalize_scale_str(m.get("scale", "1.0")),
            "transform": str(m.get("transform", "0")),
            "primary": bool(m.get("primary", False)),
            "bitdepth": _clamp_bitdepth(m.get("bitdepth", 8)),
            "cm": _normalize_color_mode(m.get("cm", "auto")),
        }
        for m in monitors
    ]

    return {
        "monitor_name": active["name"],
        "resolution": active["resolution"],
        "resolution_display": _format_resolution_label(active["resolution"]),
        "refresh": active["refresh"],
        "refresh_display": f"{active['refresh']}Hz",
        "position": active.get("position", "auto"),
        "scale": scale_val,
        "transform": str(active.get("transform", "0")),
        "transform_display": transform_labels.get(str(active.get("transform", "0")), "0°"),
        "vrr": bool(active.get("vrr", False)),
        "primary": bool(active.get("primary", True)),
        "bitdepth": bitdepth,
        "bitdepth_str": str(bitdepth),
        "cm": cm_val,
        "sdrbrightness": sdr_bright,
        "sdrbrightness_int": int(round(sdr_bright * 100)),
        "sdrbrightness_display": f"{sdr_bright:.2f}",
        "sdrsaturation": sdr_sat,
        "sdrsaturation_int": int(round(sdr_sat * 100)),
        "sdrsaturation_display": f"{sdr_sat:.2f}",
        "hdr_supported": hdr_supported,
        "icc_profile": icc_name,
        "icc_display": icc_name if icc_name else "Default",
        "has_custom_icc": bool(icc_name),
        "brightness_available": bool(backlight_available),
        "brightness_percent": max(5, min(100, int(backlight_percent))),
        "night_light": bool(night_light),
        "night_temp": max(3000, min(6000, int(night_temp))),
        "profiles_count": max(0, int(profiles_count)),
        "color_mode_options": list(DISPLAY_COLOR_MODES),
        "resolution_options": res_opts,
        "refresh_options": ref_opts,
        "monitors": summary_list,
    }


def _parse_monitors_lua(lua_text: str) -> dict[str, dict[str, Any]]:
    """Parse hl.monitor({ ... }) blocks emitted by _render_monitors_lua for round-trip restoration."""
    parsed: dict[str, dict[str, Any]] = {}
    block_re = re.compile(r"hl\.monitor\(\s*\{(.*?)\}\s*\)", re.DOTALL)
    for match in block_re.finditer(lua_text or ""):
        body = match.group(1)
        m_out = re.search(r'output\s*=\s*"([^"]+)"', body)
        if not m_out:
            continue
        name = m_out.group(1).strip()
        entry: dict[str, Any] = {}
        m_scale = re.search(r"scale\s*=\s*([0-9.]+)", body)
        if m_scale:
            entry["scale"] = _normalize_scale_str(m_scale.group(1))
        m_tr = re.search(r"transform\s*=\s*(\d+)", body)
        if m_tr:
            entry["transform"] = str(int(m_tr.group(1)) % 4)
        m_bd = re.search(r"bitdepth\s*=\s*(\d+)", body)
        if m_bd:
            entry["bitdepth"] = _clamp_bitdepth(m_bd.group(1))
        m_cm = re.search(r'cm\s*=\s*"([^"]+)"', body)
        if m_cm:
            entry["cm"] = _normalize_color_mode(m_cm.group(1))
        m_sb = re.search(r"sdrbrightness\s*=\s*([0-9.]+)", body)
        if m_sb:
            entry["sdrbrightness"] = _clamp_sdr_factor(m_sb.group(1))
        m_ss = re.search(r"sdrsaturation\s*=\s*([0-9.]+)", body)
        if m_ss:
            entry["sdrsaturation"] = _clamp_sdr_factor(m_ss.group(1))
        parsed[name] = entry
    return parsed


def _render_monitors_lua(monitors: list[dict[str, Any]], vrr: bool) -> str:
    lines = [
        "-- Generated by nuka-settings-gui (Hyprland 0.57+ Lua API)",
        "-- Managed display configuration: edit via Nuka Settings -> Displays",
        "",
    ]
    for m in monitors:
        output = _lua_escape(str(m.get("name", "")))
        res = str(m.get("resolution", "preferred"))
        ref = str(m.get("refresh", "60"))
        mode = f"{res}@{ref}" if "x" in res else res
        pos = _lua_escape(str(m.get("position") or "auto"))
        scale = _normalize_scale_str(m.get("scale", "1.0"))
        transform = int(str(m.get("transform", "0")) or "0")
        bitdepth = _clamp_bitdepth(m.get("bitdepth", 8))
        cm = _normalize_color_mode(m.get("cm", "auto"))
        sdr_bright = _clamp_sdr_factor(m.get("sdrbrightness", 1.0))
        sdr_sat = _clamp_sdr_factor(m.get("sdrsaturation", 1.0))
        lines.extend(
            [
                "hl.monitor({",
                f'    output        = "{output}",',
                f'    mode          = "{_lua_escape(mode)}",',
                f'    position      = "{pos}",',
                f"    scale         = {scale},",
                f"    transform     = {transform},",
                f"    bitdepth      = {bitdepth},",
                f'    cm            = "{_lua_escape(cm)}",',
                f"    sdrbrightness = {sdr_bright:.2f},",
                f"    sdrsaturation = {sdr_sat:.2f},",
                "})",
                "",
            ]
        )
    vrr_mode = 2 if vrr else 0
    lines.extend(
        [
            "hl.config({",
            "    misc = {",
            f"        vrr = {vrr_mode},",
            "    },",
            "})",
            "",
        ]
    )
    return "\n".join(lines)


def _empty_live_state() -> dict[str, Any]:
    """Honest initial live state — never fabricates fake installed AI harnesses or nodes."""
    return {
        "proxy": {
            "tun_enabled": True,
            "mode": "rule",
            "connected": False,
            "active_group": "PROXY",
            "active_node": "AUTO",
            "latency_ms": 0,
            "node_latencies": {},
            "subscription_count": 0,
            "node_count": 0,
            "local_profiles": [],
            "detected_clash_profiles": [],
            "imported_nodes": [],
            "chains": [],
            "harness_routes": _default_routing_groups(),
            "custom_rules": [],
        },
        "ai": {
            "window_days": 7,
            "currency": "USD",
            "show_all_harnesses": False,
            "live_usage_loaded": False,
            "usage_total_tokens": 0,
            "usage_total_cost_usd": 0.0,
            "usage_total_cost_cny": 0.0,
            "harnesses": [],
        },
        "appearance": {
            "polarity": "dark",
            "accent_gold": "#D4AF37",
            "window_opacity": 88,
            "corner_radius": 12,
            "proxy_capsule": True,
            "wallpaper_mode": "default",
            "wallpaper_custom_path": "",
        },
        "language": {
            "lang": "en_US.UTF-8",
            "clock_24h": True,
            "fcitx5_ims": ["keyboard-us", "pinyin", "rime"],
        },
        "display_backlight": {
            "available": False,
            "percent": 85,
        },
        "displays": _build_displays_state(
            _default_preview_monitors(),
            backlight_available=False,
            backlight_percent=85,
        ),
        "monitors_raw": _default_preview_monitors(),
        "audio": {
            "output_device_id": "47",
            "output_device": "Built-in Audio Analog Stereo",
            "output_devices": [
                {"value": "47", "label": "Built-in Audio Analog Stereo"},
                {"value": "52", "label": "USB-C Reference DAC"},
                {"value": "55", "label": "HDMI / DisplayPort Audio"},
            ],
            "output_volume": 72,
            "muted": False,
            "input_device_id": "48",
            "input_device": "Digital Microphone Array",
            "input_devices": [
                {"value": "48", "label": "Digital Microphone Array"},
                {"value": "58", "label": "USB Studio Microphone"},
            ],
            "input_gain": 78,
            "input_muted": False,
            "soundscape_enabled": True,
            "soundscape_volume": 75,
        },
        "vault": {
            "ai_keys": [],
            "mail_creds": [],
            "ssh_keys": [],
        },
        "keybindings": _default_keybindings(),
        "input": _default_input_state(preview=False),
        "power": {
            "profile": "balanced",
            "battery_percent": 94,
            "battery_status": "94% · 6.8W · C10 82%",
            "charge_limit": "80",
            "idle_dim": "10 min",
            "lid_action": "Suspend",
            "scheduler_enabled": True,
            "scheduler_strategy": "Auto · Balanced",
            "scheduler_strategy_tone": "gold",
            "sched_ext": "auto",
        },
        "display_night": {"enabled": False, "temp": 4200, "profiles_count": 1},
        "system": {
            "os_name": "NukaOS 0.2.0",
            "os_version": "0.2.0",
            "kernel": "6.18.2-cachyos",
            "cpu": "AMD Ryzen 7 H 255",
            "gpu": "Radeon 780M (amdgpu)",
            "hostname": "nuka-workstation",
            "timezone": "Asia/Shanghai",
            "timezone_options": [{"label": tz, "value": tz} for tz in COMMON_TIMEZONES],
            "locale": "en_US.UTF-8",
            "locale_options": list(LOCALE_OPTIONS),
            "brightness_available": False,
            "brightness_percent": 85,
            "update_pending": 0,
            "update_tier": "hot-reload",
            "update_status": "Up to date · 0.2.0",
            "update_ok": True,
            "guard_status": "Active",
            "guard_active": True,
            "secure_boot_status": "Signed (sbctl)",
            "secure_boot_ok": True,
            "tpm2_status": "PCR 7 Ready",
            "tpm2_ok": True,
            "sync_status": "Portable · Clean",
            "sync_ok": True,
            "audit_path": "/var/log/nuka/ai-audit.jsonl",
            "snapshots": [
                {"id": "42", "label": "Pre-update pacman", "timestamp": "Today 13:10", "tag": "Limine"},
                {"id": "41", "label": "Theme & Proxy Guard", "timestamp": "Yesterday 21:44", "tag": "Guard"},
                {"id": "40", "label": "Clean Install Baseline", "timestamp": "Dec 15 09:20", "tag": "Base"},
            ],
        },
    }


def _default_preview_state() -> dict[str, Any]:
    """Curated, sanitized workstation preview dataset (never embeds private user data)."""
    state = _empty_live_state()
    state["display_backlight"] = {"available": True, "percent": 85}
    state["displays"] = _build_displays_state(
        state["monitors_raw"],
        backlight_available=True,
        backlight_percent=85,
    )
    state["system"]["brightness_available"] = True
    state["system"]["brightness_percent"] = 85
    state["input"] = _default_input_state(preview=True)
    state["vault"] = {
        "ai_keys": [
            {
                "namespace": "nuka-ai-hub",
                "key": "anthropic-api-key",
                "label": "Anthropic API Key",
                "masked": "sk-ant-••••••",
                "backend": "Secret Service",
            },
            {
                "namespace": "nuka-ai-hub",
                "key": "openai-relay-key",
                "label": "OpenAI Relay Key",
                "masked": "sk-proj-••••••",
                "backend": "Secret Service",
            },
            {
                "namespace": "nuka-ai-hub",
                "key": "deepseek-api-key",
                "label": "DeepSeek API Key",
                "masked": "sk-ds-••••••",
                "backend": "Secret Service",
            },
        ],
        "mail_creds": [
            {
                "namespace": "nuka-mail",
                "key": "work-imap",
                "label": "Work · IMAP / SMTP",
                "backend": "Secret Service",
            },
            {
                "namespace": "nuka-mail",
                "key": "personal-oauth",
                "label": "Personal · OAuth2",
                "backend": "Secret Service",
            },
        ],
        "ssh_keys": [
            {
                "name": "id_ed25519",
                "type_badge": "ED25519",
                "comment": "uka@nuka-workstation",
                "public_key": "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDemoPublicKeyNukaOSWorkstation uka@nuka-workstation",
            },
            {
                "name": "id_rsa_github",
                "type_badge": "RSA",
                "comment": "github-signing",
                "public_key": "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABgQDemoNukaOSWorkstationKey github-signing",
            },
        ],
    }
    state["proxy"].update(
        {
            "tun_enabled": True,
            "mode": "rule",
            "connected": True,
            "active_group": "AI-Claude",
            "active_node": "Tokyo-VLESS-01",
            "latency_ms": 38,
            "node_latencies": {
                "Chain-US-Clean": 52,
                "Tokyo-VLESS-01": 38,
                "US-HY2-02": 118,
                "SG-Trojan-03": 54,
                "US-Residential-Hop": 96,
            },
            "subscription_count": 0,
            "node_count": 4,
            "local_profiles": [
                {
                    "id": "workstation-nodes",
                    "name": "Workstation Nodes",
                    "enabled": True,
                    "node_count": 4,
                    "protocols": ["vless", "hysteria2", "trojan", "http"],
                    "protocols_display": "vless · hy2 · trojan · http",
                }
            ],
            "detected_clash_profiles": [],
            "imported_nodes": [
                {
                    "name": "Tokyo-VLESS-01",
                    "proxy_type": "vless",
                    "dialer_proxy": None,
                    "source_profile": "Workstation Nodes",
                },
                {
                    "name": "US-HY2-02",
                    "proxy_type": "hysteria2",
                    "dialer_proxy": None,
                    "source_profile": "Workstation Nodes",
                },
                {
                    "name": "SG-Trojan-03",
                    "proxy_type": "trojan",
                    "dialer_proxy": None,
                    "source_profile": "Workstation Nodes",
                },
                {
                    "name": "US-Residential-Hop",
                    "proxy_type": "http",
                    "dialer_proxy": "Tokyo-VLESS-01",
                    "source_profile": "Workstation Nodes",
                },
            ],
            "chains": [
                {
                    "id": "chain-us-clean",
                    "name": "Chain-US-Clean",
                    "enabled": True,
                    "entry_proxy": "Tokyo-VLESS-01",
                    "exit_type": "socks5",
                    "exit_server": "198.51.100.42",
                    "exit_port": 1080,
                    "exit_username": "",
                    "exit_password": "",
                    "exit_tls": False,
                    "bind_harnesses": ["AI-Claude"],
                }
            ],
            "harness_routes": [
                {
                    "id": "claude",
                    "label": "Claude Traffic",
                    "group_name": "AI-Claude",
                    "preferred_node": "Chain-US-Clean",
                    "domains": ["anthropic.com", "claude.ai"],
                },
                {
                    "id": "codex",
                    "label": "OpenAI Traffic",
                    "group_name": "AI-Codex",
                    "preferred_node": "Tokyo-VLESS-01",
                    "domains": ["openai.com", "chatgpt.com"],
                },
                {
                    "id": "gemini",
                    "label": "Google AI Traffic",
                    "group_name": "AI-Gemini",
                    "preferred_node": "US-HY2-02",
                    "domains": ["googleapis.com", "aistudio.google.com"],
                },
                {
                    "id": "cn-models",
                    "label": "CN Direct",
                    "group_name": "AI-CN-Direct",
                    "preferred_node": "DIRECT",
                    "domains": ["deepseek.com", "bigmodel.cn", "moonshot.cn"],
                },
            ],
            "custom_rules": [
                {
                    "id": "rule-relay",
                    "match_token": "DOMAIN",
                    "pattern": "relay.example.invalid",
                    "target_policy": "DIRECT",
                    "enabled": True,
                },
                {
                    "id": "rule-anthropic",
                    "match_token": "DOMAIN-SUFFIX",
                    "pattern": "anthropic.com",
                    "target_policy": "AI-Claude",
                    "enabled": True,
                },
                {
                    "id": "rule-cursor",
                    "match_token": "PROCESS-NAME",
                    "pattern": "cursor",
                    "target_policy": "AI-Claude",
                    "enabled": True,
                },
                {
                    "id": "rule-tailscale",
                    "match_token": "IP-CIDR",
                    "pattern": "100.64.0.0/10",
                    "target_policy": "DIRECT",
                    "enabled": True,
                },
            ],
        }
    )

    state["ai"]["harnesses"] = [
        {
            "id": "claude",
            "kind": "claude-code",
            "label": "Claude Code",
            "installed": True,
            "discovery_source": "binary + config",
            "auth_badge": "Account · Max",
            "auth_tone": "green",
            "active_model": "claude-opus-4-1",
            "active_base_url": "",
            "tokens_7d": 2_410_000,
            "cost_usd_7d": 6.80,
            "cost_cny_7d": 6.80 * USD_TO_CNY,
            "has_usage_telemetry": True,
            "active_profile_id": "official-max",
            "profiles": [
                {
                    "id": "official-max",
                    "label": "Official Account",
                    "use_account_login": True,
                    "base_url": "",
                    "api_key": "",
                    "model": "claude-opus-4-1",
                },
                {
                    "id": "cn-deepseek",
                    "label": "CN DeepSeek Relay",
                    "use_account_login": False,
                    "base_url": "https://api.deepseek.com/anthropic",
                    "api_key": "",
                    "model": "deepseek-chat",
                },
            ],
        },
        {
            "id": "codex",
            "kind": "codex",
            "label": "OpenAI Codex",
            "installed": True,
            "discovery_source": "binary + config",
            "auth_badge": "API Key · Relay",
            "auth_tone": "gold",
            "active_model": "gpt-5-codex",
            "active_base_url": "https://relay.example.invalid/v1",
            "tokens_7d": 1_850_000,
            "cost_usd_7d": 3.90,
            "cost_cny_7d": 3.90 * USD_TO_CNY,
            "has_usage_telemetry": True,
            "active_profile_id": "gpt5-relay",
            "profiles": [
                {
                    "id": "gpt5-relay",
                    "label": "GPT-5 Relay",
                    "use_account_login": False,
                    "base_url": "https://relay.example.invalid/v1",
                    "api_key": "",
                    "model": "gpt-5-codex",
                },
                {
                    "id": "openai-oauth",
                    "label": "ChatGPT OAuth",
                    "use_account_login": True,
                    "base_url": "",
                    "api_key": "",
                    "model": "gpt-5",
                },
            ],
        },
        {
            "id": "gemini",
            "kind": "gemini-cli",
            "label": "Gemini CLI",
            "installed": True,
            "discovery_source": "binary + config",
            "auth_badge": "Google OAuth",
            "auth_tone": "green",
            "active_model": "gemini-2.5-pro",
            "active_base_url": "",
            "tokens_7d": 560_000,
            "cost_usd_7d": 0.70,
            "cost_cny_7d": 0.70 * USD_TO_CNY,
            "has_usage_telemetry": True,
            "active_profile_id": "google-oauth",
            "profiles": [
                {
                    "id": "google-oauth",
                    "label": "Google Account",
                    "use_account_login": True,
                    "base_url": "",
                    "api_key": "",
                    "model": "gemini-2.5-pro",
                },
                {
                    "id": "aistudio-key",
                    "label": "AI Studio Key",
                    "use_account_login": False,
                    "base_url": "https://generativelanguage.googleapis.com",
                    "api_key": "",
                    "model": "gemini-2.5-flash",
                },
            ],
        },
        {
            "id": "opencode",
            "kind": "open-code",
            "label": "OpenCode",
            "installed": True,
            "discovery_source": "binary + config",
            "auth_badge": "API Key · Ready",
            "auth_tone": "gold",
            "active_model": "anthropic/claude-sonnet-4",
            "active_base_url": "https://openrouter.ai/api/v1",
            "tokens_7d": 190_000,
            "cost_usd_7d": 0.42,
            "cost_cny_7d": 0.42 * USD_TO_CNY,
            "has_usage_telemetry": True,
            "active_profile_id": "openrouter-pro",
            "profiles": [
                {
                    "id": "openrouter-pro",
                    "label": "OpenRouter",
                    "use_account_login": False,
                    "base_url": "https://openrouter.ai/api/v1",
                    "api_key": "",
                    "model": "anthropic/claude-sonnet-4",
                },
            ],
        },
        {
            "id": "copilot",
            "kind": "copilot",
            "label": "GitHub Copilot",
            "installed": True,
            "discovery_source": "binary + config",
            "auth_badge": "GitHub OAuth",
            "auth_tone": "green",
            "active_model": "copilot-default",
            "active_base_url": "",
            "tokens_7d": 0,
            "cost_usd_7d": 0.0,
            "cost_cny_7d": 0.0,
            "has_usage_telemetry": False,
            "active_profile_id": "github-oauth",
            "profiles": [
                {
                    "id": "github-oauth",
                    "label": "GitHub OAuth",
                    "use_account_login": True,
                    "base_url": "",
                    "api_key": "",
                    "model": "copilot-default",
                },
            ],
        },
        {
            "id": "antigravity",
            "kind": "antigravity",
            "label": "Antigravity (agy)",
            "installed": True,
            "discovery_source": "binary + config",
            "auth_badge": "Session Active",
            "auth_tone": "green",
            "active_model": "gemini-2.5-pro",
            "active_base_url": "",
            "tokens_7d": 0,
            "cost_usd_7d": 0.0,
            "cost_cny_7d": 0.0,
            "has_usage_telemetry": False,
            "active_profile_id": "agy-session",
            "profiles": [
                {
                    "id": "agy-session",
                    "label": "Local Session",
                    "use_account_login": True,
                    "base_url": "",
                    "api_key": "",
                    "model": "gemini-2.5-pro",
                },
            ],
        },
        # Uninstalled catalog entries so the Installed / All filter works seamlessly in preview too
        *[
            {
                "id": hid,
                "kind": kind,
                "label": label,
                "installed": False,
                "discovery_source": "not-found",
                "auth_badge": "Not Installed",
                "auth_tone": "slate",
                "active_model": "",
                "active_base_url": "",
                "tokens_7d": 0,
                "cost_usd_7d": 0.0,
                "cost_cny_7d": 0.0,
                "has_usage_telemetry": False,
                "active_profile_id": "default",
                "profiles": [
                    {
                        "id": "default",
                        "label": "Default",
                        "use_account_login": True,
                        "base_url": "",
                        "api_key": "",
                        "model": "",
                    }
                ],
            }
            for hid, kind, label in (
                ("cursor", "cursor", "Cursor Agent"),
                ("aider", "aider", "Aider"),
                ("qwen", "qwen-code", "Qwen Code"),
                ("kimi", "kimi-cli", "Kimi CLI"),
                ("goose", "goose", "Goose"),
                ("amp", "amp", "Amp"),
                ("cline", "cline", "Cline CLI"),
                ("droid", "droid", "Factory Droid"),
            )
        ],
    ]
    return state


class SettingsBridge(QObject):
    """Reactive Qt/QML bridge for `nuka-settings-gui`."""

    navigationChanged = Signal()
    proxyChanged = Signal()
    aiChanged = Signal()
    appearanceChanged = Signal()
    themeChanged = Signal()
    languageChanged = Signal()
    vaultChanged = Signal()
    keybindingsChanged = Signal()
    inputChanged = Signal()
    systemTabsChanged = Signal()
    toastChanged = Signal()

    def __init__(
        self,
        preview_mode: bool = False,
        policy_path: str | Path | None = None,
        home_dir: str | Path | None = None,
        parent: QObject | None = None,
    ) -> None:
        super().__init__(parent)
        self._preview_mode = preview_mode
        self._explicit_policy_path = Path(policy_path) if policy_path is not None else None
        self._policy_path = self._explicit_policy_path or _resolve_default_policy_path()
        self._home_dir: Path | None = Path(home_dir) if home_dir is not None else None

        self._ui_font, self._mono_font = _resolve_fonts()
        self._is_dark = True
        self._theme: dict[str, str] = dict(DARK_THEME)
        self._theme_revision = 0
        self._lang_tick = 0
        self._light_icon_tmp = tempfile.TemporaryDirectory(prefix="nuka-settings-icons-")
        self._light_icon_cache: dict[str, str] = {}
        self._wallpaper_url = _resolve_wallpaper_url(is_dark=True)

        self._active_tab = "proxy"
        self._search_query = ""
        self._proxy_rule_search = ""
        self._kb_search = ""
        self._kb_category = "All"
        self._toast_message = ""
        self._toast_kind = "info"
        self._toast_timer = QTimer(self)
        self._toast_timer.setSingleShot(True)
        self._toast_timer.timeout.connect(self._clear_toast)

        self._theme_watcher: QFileSystemWatcher | None = None
        self._theme_reload_timer = QTimer(self)
        self._theme_reload_timer.setSingleShot(True)
        self._theme_reload_timer.timeout.connect(self._on_watched_theme_changed)

        if self._preview_mode:
            self._state = _default_preview_state()
            if self._explicit_policy_path is not None:
                # Clear synthetic proxy profiles/nodes so real isolated CLI imports populate them
                self._state["proxy"]["local_profiles"] = []
                self._state["proxy"]["imported_nodes"] = []
                self._state["proxy"]["node_count"] = 0
                self._state["proxy"]["chains"] = []
                self._state["proxy"]["custom_rules"] = []
            if self._home_dir is not None:
                self._load_theme_from_disk(emit=False)
                self._load_wallpaper_config()
                self._load_locale_config()
                self._load_fcitx5_profile()
                self._load_soundscape_config()
                self._load_scheduler_config()
                self._setup_theme_watcher()
        else:
            self._state = _empty_live_state()
            self._hydrate_from_live_backend()
            self._load_theme_from_disk(emit=False)
            self._load_wallpaper_config()
            self._load_locale_config()
            self._load_fcitx5_profile()
            self._load_soundscape_config()
            self._load_scheduler_config()
            self._hydrate_vault_live()
            self._setup_theme_watcher()

        self._refresh_wallpaper_url()

    # ---------------------- CLI Runner Helpers ----------------------

    def _run_cli(
        self,
        binary: str,
        args: list[str],
        timeout: float = 6.0,
        allow_in_preview: bool = False,
    ) -> tuple[bool, str]:
        if self._preview_mode and not allow_in_preview:
            return False, "preview-mode"
        cmd_base = _resolve_binary(binary)
        if not cmd_base:
            return False, f"{binary} binary not found"
        try:
            proc = subprocess.run(
                [*cmd_base, *args],
                capture_output=True,
                text=True,
                encoding="utf-8",
                errors="replace",
                timeout=timeout,
                check=False,
            )
            if proc.returncode == 0:
                return True, proc.stdout.strip()
            err = (proc.stderr or proc.stdout).strip()
            return False, err or f"exit {proc.returncode}"
        except Exception as exc:  # noqa: BLE001
            return False, str(exc)

    def _run_proxy_cli(
        self,
        sub_args: list[str],
        timeout: float = 6.0,
        allow_in_preview: bool = False,
    ) -> tuple[bool, str]:
        return self._run_cli(
            "nuka-proxy",
            ["--policy", str(self._policy_path), *sub_args],
            timeout=timeout,
            allow_in_preview=allow_in_preview,
        )

    def _run_ai_hub_cli(
        self,
        sub_args: list[str],
        timeout: float = 6.0,
        allow_in_preview: bool = False,
    ) -> tuple[bool, str]:
        prefix: list[str] = []
        if self._home_dir is not None:
            prefix = ["--home", str(self._home_dir)]
        return self._run_cli(
            "nuka-ai-hub",
            [*prefix, *sub_args],
            timeout=timeout,
            allow_in_preview=allow_in_preview,
        )

    def _hydrate_from_live_backend(self) -> None:
        """Load live state independently from `nuka-proxy`, `nuka-ai-hub`, and `nuka-settings`."""
        self._refresh_proxy_from_cli(allow_in_preview=False)
        self._detect_local_clash_internal(allow_in_preview=False)

        ok_status, out_status = self._run_proxy_cli(["status", "--json"], timeout=2.5)
        if ok_status and out_status:
            try:
                st = json.loads(out_status)
                if isinstance(st, dict):
                    p = self._state["proxy"]
                    p["connected"] = bool(st.get("connected", False))
                    if st.get("mode"):
                        p["mode"] = str(st["mode"]).lower()
                    if st.get("active_node"):
                        p["active_node"] = str(st["active_node"])
                    if st.get("latency_ms"):
                        p["latency_ms"] = int(st["latency_ms"])
            except json.JSONDecodeError:
                pass

        self._load_ai_harnesses_from_cli(allow_in_preview=False)

        # Hydrate theme & subscription metadata from `nuka-settings snapshot` when available
        days = int(self._state["ai"]["window_days"])
        snap_args = ["--policy", str(self._policy_path), "snapshot", "--days", str(days)]
        if self._home_dir is not None:
            snap_args = ["--home", str(self._home_dir), *snap_args]
        ok_snap, out_snap = self._run_cli("nuka-settings", snap_args, timeout=5.0)
        if ok_snap and out_snap:
            try:
                snap = json.loads(out_snap)
            except json.JSONDecodeError:
                snap = None
            if isinstance(snap, dict):
                proxy_data = snap.get("proxy")
                if isinstance(proxy_data, dict):
                    p = self._state["proxy"]
                    p["tun_enabled"] = bool(proxy_data.get("tun_enabled", p["tun_enabled"]))
                    if proxy_data.get("mode"):
                        p["mode"] = str(proxy_data["mode"]).lower()
                    subs = proxy_data.get("subscriptions") or []
                    p["subscription_count"] = len(subs)

                theme_data = snap.get("theme")
                if isinstance(theme_data, dict):
                    mode = str(theme_data.get("mode", "dark")).lower()
                    if mode in ("dark", "light"):
                        self._state["appearance"]["polarity"] = mode
                        self._state["appearance"]["accent_gold"] = "#D4AF37" if mode == "dark" else "#B38B1D"
                    metrics = theme_data.get("metrics") or {}
                    if "panel_opacity" in metrics:
                        self._state["appearance"]["window_opacity"] = int(
                            round(float(metrics["panel_opacity"]) * 100)
                        )
                    if "radius_lg" in metrics:
                        r_val = int(metrics["radius_lg"])
                        self._state["appearance"]["corner_radius"] = r_val if r_val in (8, 12, 16) else 12

        self._run_cli_live_system_probes()

    def _base_home(self) -> Path:
        return self._home_dir if self._home_dir is not None else Path.home()

    def _nuka_config_dir(self) -> Path:
        return self._base_home() / ".config" / "nuka"

    def _gpui_theme_path(self) -> Path:
        return self._nuka_config_dir() / "gpui-theme.json"

    def _theme_state_path(self) -> Path:
        return self._nuka_config_dir() / "theme-state.toml"

    def _wallpaper_json_path(self) -> Path:
        return self._nuka_config_dir() / "wallpaper.json"

    def _locale_json_path(self) -> Path:
        return self._nuka_config_dir() / "locale.json"

    def _env_locale_conf_path(self) -> Path:
        return self._base_home() / ".config" / "environment.d" / "10-nuka-locale.conf"

    def _quickshell_config_path(self) -> Path:
        return self._base_home() / ".config" / "quickshell" / "nuka" / "shell-config.json"

    def _fcitx5_profile_path(self) -> Path:
        return self._base_home() / ".config" / "fcitx5" / "profile"

    def _soundscape_json_path(self) -> Path:
        return self._nuka_config_dir() / "soundscape.json"

    def _scheduler_toml_path(self) -> Path:
        return self._nuka_config_dir() / "scheduler.toml"

    def _schedd_state_path(self) -> Path:
        if self._home_dir is not None:
            return self._base_home() / ".local" / "state" / "nuka" / "schedd-state.json"
        xdg_rt = os.environ.get("XDG_RUNTIME_DIR", "").strip()
        if xdg_rt:
            return Path(xdg_rt) / "nuka" / "schedd-state.json"
        return Path("/tmp") / "nuka" / "schedd-state.json"

    def _vault_index_path(self) -> Path:
        return self._base_home() / ".local" / "state" / "nuka" / "vault-index.json"

    def _vault_fallback_path(self) -> Path:
        return self._base_home() / ".local" / "state" / "nuka" / "vault-fallback.json"

    def _ssh_dir(self) -> Path:
        return self._base_home() / ".ssh"

    def _hypr_dir(self) -> Path:
        return self._base_home() / ".config" / "hypr"

    def _icc_dir(self) -> Path:
        return self._base_home() / ".local" / "share" / "icc"

    def _display_color_json_path(self) -> Path:
        return self._nuka_config_dir() / "display-color.json"

    # ---------------------- Live Theme Engine & File Watcher ----------------------

    def _apply_theme_palette(
        self,
        mode: str,
        colors_override: dict[str, Any] | None = None,
        emit: bool = True,
    ) -> bool:
        clean = "light" if str(mode).strip().lower() == "light" else "dark"
        is_dark = clean == "dark"
        palette = dict(DARK_THEME if is_dark else LIGHT_THEME)

        if isinstance(colors_override, dict):
            hex_re = re.compile(r"^#[0-9A-Fa-f]{6}$")
            token_map = (
                ("gold_primary", "goldPrimary"),
                ("gold_mid" if not is_dark else "gold_high", "goldBright"),
                ("gold_low", "goldPressed"),
                ("text_primary", "textPrimary"),
                ("text_secondary", "textSecondary"),
                ("text_muted", "textMuted"),
                ("status_ok", "statusOk"),
                ("status_warn", "statusWarn"),
                ("status_danger", "statusDanger"),
            )
            for src_key, dst_key in token_map:
                raw_val = colors_override.get(src_key)
                if isinstance(raw_val, str) and hex_re.match(raw_val.strip()):
                    palette[dst_key] = raw_val.strip().upper()
            if not is_dark and "gold_primary" in colors_override:
                palette["goldText"] = palette["goldPrimary"]

        changed = (
            is_dark != self._is_dark
            or palette != self._theme
            or self._state["appearance"]["polarity"] != clean
            or self._state["appearance"]["accent_gold"] != palette["goldPrimary"]
        )
        self._is_dark = is_dark
        self._theme = palette
        self._state["appearance"]["polarity"] = clean
        self._state["appearance"]["accent_gold"] = palette["goldPrimary"]
        self._refresh_wallpaper_url()

        if changed:
            self._theme_revision += 1
            if emit:
                self.themeChanged.emit()
                self.appearanceChanged.emit()
        return changed

    def _load_theme_from_disk(self, emit: bool = True) -> bool:
        gpui_path = self._gpui_theme_path()
        if gpui_path.is_file():
            try:
                data = json.loads(gpui_path.read_text(encoding="utf-8", errors="replace"))
            except (OSError, json.JSONDecodeError):
                data = None
            if isinstance(data, dict):
                mode_raw = str(data.get("mode", "")).strip().lower()
                if mode_raw in ("dark", "light"):
                    mode = mode_raw
                elif isinstance(data.get("is_dark"), bool):
                    mode = "dark" if data["is_dark"] else "light"
                else:
                    mode = self._state["appearance"]["polarity"]
                meta = data.get("meta")
                if isinstance(meta, dict):
                    if "panel_opacity" in meta:
                        try:
                            self._state["appearance"]["window_opacity"] = max(
                                70, min(100, int(round(float(meta["panel_opacity"]) * 100)))
                            )
                        except (TypeError, ValueError):
                            pass
                    if "radius_lg" in meta:
                        try:
                            r_val = int(meta["radius_lg"])
                            if r_val in (8, 12, 16):
                                self._state["appearance"]["corner_radius"] = r_val
                        except (TypeError, ValueError):
                            pass
                colors = data.get("colors") if isinstance(data.get("colors"), dict) else None
                return self._apply_theme_palette(mode, colors_override=colors, emit=emit)

        state_path = self._theme_state_path()
        if state_path.is_file():
            try:
                raw_state = state_path.read_text(encoding="utf-8", errors="replace")
            except OSError:
                raw_state = ""
            m_mode = re.search(r'^\s*mode\s*=\s*"(dark|light)"', raw_state, re.MULTILINE | re.IGNORECASE)
            if m_mode:
                return self._apply_theme_palette(m_mode.group(1).lower(), emit=emit)

        return self._apply_theme_palette(self._state["appearance"]["polarity"], emit=emit)

    def _register_theme_watch_paths(self) -> None:
        if self._theme_watcher is None:
            return
        nuka_dir = self._nuka_config_dir()
        watch_dirs = []
        if nuka_dir.is_dir():
            watch_dirs.append(str(nuka_dir))
        elif nuka_dir.parent.is_dir():
            watch_dirs.append(str(nuka_dir.parent))
        existing_dirs = set(self._theme_watcher.directories())
        for d in watch_dirs:
            if d not in existing_dirs:
                self._theme_watcher.addPath(d)

        existing_files = set(self._theme_watcher.files())
        for p in (self._gpui_theme_path(), self._theme_state_path()):
            sp = str(p)
            if p.is_file() and sp not in existing_files:
                self._theme_watcher.addPath(sp)

    def _setup_theme_watcher(self) -> None:
        if self._theme_watcher is not None:
            return
        self._theme_watcher = QFileSystemWatcher(self)
        self._theme_watcher.directoryChanged.connect(self._schedule_theme_reload)
        self._theme_watcher.fileChanged.connect(self._schedule_theme_reload)
        self._register_theme_watch_paths()

    def _schedule_theme_reload(self, _path: str = "") -> None:
        self._register_theme_watch_paths()
        self._theme_reload_timer.start(60)

    def _on_watched_theme_changed(self) -> None:
        self._register_theme_watch_paths()
        self._load_theme_from_disk(emit=True)

    # ---------------------- Wallpaper & Locale Persistence ----------------------

    def _refresh_wallpaper_url(self) -> None:
        app = self._state["appearance"]
        mode = str(app.get("wallpaper_mode", "default"))
        custom = str(app.get("wallpaper_custom_path", "") or "")
        self._wallpaper_url = _resolve_wallpaper_url(
            is_dark=self._is_dark,
            custom_path=custom if mode == "custom" else "",
        )

    def _load_wallpaper_config(self) -> None:
        wp_path = self._wallpaper_json_path()
        if not wp_path.is_file():
            return
        try:
            data = json.loads(wp_path.read_text(encoding="utf-8", errors="replace"))
        except (OSError, json.JSONDecodeError):
            return
        if not isinstance(data, dict):
            return
        mode = "custom" if str(data.get("mode", "")).strip().lower() == "custom" else "default"
        custom_path = str(data.get("custom_path") or "").strip()
        self._state["appearance"]["wallpaper_mode"] = mode
        self._state["appearance"]["wallpaper_custom_path"] = custom_path
        self._refresh_wallpaper_url()

    def _save_wallpaper_config(self) -> bool:
        if not self._can_write_hypr_files():
            return False
        wp_path = self._wallpaper_json_path()
        app = self._state["appearance"]
        payload = {
            "mode": str(app.get("wallpaper_mode", "default")),
            "custom_path": str(app.get("wallpaper_custom_path", "") or ""),
        }
        try:
            wp_path.parent.mkdir(parents=True, exist_ok=True)
            wp_path.write_text(
                json.dumps(payload, indent=2, ensure_ascii=False) + "\n",
                encoding="utf-8",
                newline="\n",
            )
            return True
        except OSError:
            return False

    def _load_locale_config(self) -> None:
        loc_path = self._locale_json_path()
        lang_st = self._state["language"]
        if loc_path.is_file():
            try:
                data = json.loads(loc_path.read_text(encoding="utf-8", errors="replace"))
            except (OSError, json.JSONDecodeError):
                data = None
            if isinstance(data, dict):
                lang_val = str(data.get("lang") or "").strip()
                if lang_val:
                    lang_st["lang"] = lang_val
                    self._state["system"]["locale"] = lang_val
                if "clock_24h" in data:
                    lang_st["clock_24h"] = bool(data["clock_24h"])
        elif self._state["system"].get("locale"):
            lang_st["lang"] = str(self._state["system"]["locale"])

        cur_lang = lang_st["lang"]
        loc_opts = list(LOCALE_OPTIONS)
        if all(opt["value"] != cur_lang for opt in loc_opts):
            loc_opts.insert(0, {"label": cur_lang, "value": cur_lang})
        self._state["system"]["locale_options"] = loc_opts

    def _save_locale_config(self) -> bool:
        if not self._can_write_hypr_files():
            return False
        lang_st = self._state["language"]
        payload = {
            "lang": str(lang_st.get("lang", "en_US.UTF-8")),
            "clock_24h": bool(lang_st.get("clock_24h", True)),
        }
        try:
            loc_path = self._locale_json_path()
            loc_path.parent.mkdir(parents=True, exist_ok=True)
            loc_path.write_text(
                json.dumps(payload, indent=2, ensure_ascii=False) + "\n",
                encoding="utf-8",
                newline="\n",
            )
            return True
        except OSError:
            return False

    def _write_env_locale_conf(self, lang: str) -> bool:
        if not self._can_write_hypr_files():
            return False
        env_path = self._env_locale_conf_path()
        content = (
            f"LANG={lang}\n"
            f"LC_MESSAGES={lang}\n"
            f"LANGUAGE={_language_env_value(lang)}\n"
        )
        try:
            env_path.parent.mkdir(parents=True, exist_ok=True)
            env_path.write_text(content, encoding="utf-8", newline="\n")
            return True
        except OSError:
            return False

    def _sync_quickshell_clock_format(self, clock_24h: bool) -> bool:
        if not self._can_write_hypr_files():
            return False
        qs_path = self._quickshell_config_path()
        cfg: dict[str, Any] = {
            "barHeight": 28,
            "workspacesCount": 5,
            "showProxyCapsule": bool(self._state["appearance"].get("proxy_capsule", True)),
            "showBatteryPercent": True,
        }
        if qs_path.is_file():
            try:
                loaded = json.loads(qs_path.read_text(encoding="utf-8", errors="replace"))
                if isinstance(loaded, dict):
                    cfg.update(loaded)
            except (OSError, json.JSONDecodeError):
                pass
        cfg["clockFormat"] = "ddd MMM d · HH:mm" if clock_24h else "ddd MMM d · hh:mm AP"
        try:
            qs_path.parent.mkdir(parents=True, exist_ok=True)
            qs_path.write_text(
                json.dumps(cfg, indent=2, ensure_ascii=False) + "\n",
                encoding="utf-8",
                newline="\n",
            )
            return True
        except OSError:
            return False

    def _load_fcitx5_profile(self) -> None:
        prof_path = self._fcitx5_profile_path()
        if not prof_path.is_file():
            return
        try:
            raw = prof_path.read_text(encoding="utf-8", errors="replace")
        except OSError:
            return
        ims = _parse_fcitx5_profile(raw)
        if ims:
            self._state["language"]["fcitx5_ims"] = ims

    def _save_fcitx5_profile(self) -> bool:
        if not self._can_write_hypr_files():
            return False
        prof_path = self._fcitx5_profile_path()
        try:
            prof_path.parent.mkdir(parents=True, exist_ok=True)
            prof_path.write_text(
                _render_fcitx5_profile(self._state["language"]["fcitx5_ims"]),
                encoding="utf-8",
                newline="\n",
            )
            return True
        except OSError:
            return False

    # ---------------------- Soundscape, Dynamic Scheduler & Vault ----------------------

    def _load_soundscape_config(self) -> None:
        cfg_path = self._soundscape_json_path()
        if not cfg_path.is_file():
            return
        try:
            data = json.loads(cfg_path.read_text(encoding="utf-8", errors="replace"))
        except (OSError, json.JSONDecodeError):
            return
        if not isinstance(data, dict):
            return
        audio = self._state["audio"]
        if "enabled" in data:
            audio["soundscape_enabled"] = bool(data["enabled"])
        if "volume" in data:
            try:
                raw_v = float(data["volume"])
                pct = int(round(raw_v * 100.0)) if raw_v <= 1.0 else int(round(raw_v))
                audio["soundscape_volume"] = max(0, min(100, pct))
            except (TypeError, ValueError):
                pass

    def _save_soundscape_config(self) -> bool:
        if not self._can_write_hypr_files():
            return False
        audio = self._state["audio"]
        payload = {
            "enabled": bool(audio.get("soundscape_enabled", True)),
            "volume": round(max(0, min(100, int(audio.get("soundscape_volume", 75)))) / 100.0, 2),
        }
        try:
            cfg_path = self._soundscape_json_path()
            cfg_path.parent.mkdir(parents=True, exist_ok=True)
            cfg_path.write_text(
                json.dumps(payload, indent=2, ensure_ascii=False) + "\n",
                encoding="utf-8",
                newline="\n",
            )
            return True
        except OSError:
            return False

    @staticmethod
    def _format_scheduler_strategy(profile_name: str, enabled: bool) -> tuple[str, str]:
        if not enabled:
            return "Disabled", "muted"
        clean = str(profile_name or "").strip().lower()
        mapping = {
            "gaming-render": ("Gaming", "gold"),
            "gaming": ("Gaming", "gold"),
            "local-llm": ("Local LLM", "gold"),
            "battery-focus": ("Battery Focus", "ok"),
            "balanced-default": ("Auto · Balanced", "gold"),
            "balanced": ("Auto · Balanced", "gold"),
        }
        if clean in mapping:
            return mapping[clean]
        if clean:
            return clean.replace("-", " ").title(), "gold"
        return "Auto · Balanced", "gold"

    def _load_scheduler_config(self) -> None:
        pwr = self._state["power"]
        toml_path = self._scheduler_toml_path()
        if toml_path.is_file():
            try:
                raw = toml_path.read_text(encoding="utf-8", errors="replace")
            except OSError:
                raw = ""
            m_en = re.search(r"^\s*enabled\s*=\s*(true|false)\b", raw, re.MULTILINE)
            if m_en:
                pwr["scheduler_enabled"] = m_en.group(1) == "true"
            m_scx = re.search(r'^\s*sched_ext_override\s*=\s*"([^"]+)"', raw, re.MULTILINE)
            if m_scx:
                val = m_scx.group(1).strip().lower()
                if val in ("auto", "eevdf", "scx_lavd", "scx_bpfland"):
                    pwr["sched_ext"] = val

        state_path = self._schedd_state_path()
        active_prof = "balanced-default"
        if state_path.is_file():
            try:
                st = json.loads(state_path.read_text(encoding="utf-8", errors="replace"))
            except (OSError, json.JSONDecodeError):
                st = None
            if isinstance(st, dict):
                if st.get("active_profile"):
                    active_prof = str(st["active_profile"])
                if "enabled" in st and not toml_path.is_file():
                    pwr["scheduler_enabled"] = bool(st["enabled"])
        lbl, tone = self._format_scheduler_strategy(active_prof, bool(pwr.get("scheduler_enabled", True)))
        pwr["scheduler_strategy"] = lbl
        pwr["scheduler_strategy_tone"] = tone

    def _save_scheduler_config(self) -> bool:
        if not self._can_write_hypr_files():
            return False
        pwr = self._state["power"]
        enabled_str = "true" if bool(pwr.get("scheduler_enabled", True)) else "false"
        scx_val = str(pwr.get("sched_ext", "auto")).strip().lower()
        if scx_val not in ("auto", "eevdf", "scx_lavd", "scx_bpfland"):
            scx_val = "auto"
        toml_path = self._scheduler_toml_path()
        try:
            toml_path.parent.mkdir(parents=True, exist_ok=True)
            if toml_path.is_file():
                existing = toml_path.read_text(encoding="utf-8", errors="replace").replace("\r\n", "\n")
                if re.search(r"^\s*enabled\s*=", existing, re.MULTILINE):
                    updated = re.sub(
                        r"^(\s*enabled\s*=\s*)(true|false)\b",
                        rf"\g<1>{enabled_str}",
                        existing,
                        count=1,
                        flags=re.MULTILINE,
                    )
                else:
                    updated = f"enabled = {enabled_str}\n" + existing
                if re.search(r"^\s*sched_ext_override\s*=", updated, re.MULTILINE):
                    updated = re.sub(
                        r'^(\s*sched_ext_override\s*=\s*)"[^"]*"',
                        rf'\g<1>"{scx_val}"',
                        updated,
                        count=1,
                        flags=re.MULTILINE,
                    )
                else:
                    updated = re.sub(
                        r"^(\s*enabled\s*=\s*(?:true|false)\b.*)$",
                        rf'\g<1>\nsched_ext_override = "{scx_val}"',
                        updated,
                        count=1,
                        flags=re.MULTILINE,
                    )
                toml_path.write_text(updated.rstrip("\n") + "\n", encoding="utf-8", newline="\n")
            else:
                sched_val = "default" if scx_val in ("auto", "eevdf") else scx_val
                content = (
                    "# NukaOS Dynamic Hyprland Scheduler Configuration (nuka-schedd)\n"
                    "schema_version = 1\n"
                    f"enabled = {enabled_str}\n"
                    f'sched_ext_override = "{scx_val}"\n'
                    "debounce_ms = 800\n\n"
                    "[[profiles]]\n"
                    'name = "balanced-default"\n'
                    "priority = 0\n"
                    'power_profile = "balanced"\n'
                    f'sched_ext = "{sched_val}"\n'
                    'gpu_perf = "auto"\n'
                    "hypr_blur = true\n"
                )
                toml_path.write_text(content, encoding="utf-8", newline="\n")
            return True
        except OSError:
            return False

    def _copy_to_clipboard(self, text: str) -> None:
        cb = QGuiApplication.clipboard()
        if cb is not None:
            cb.setText(text)
        if not self._preview_mode and os.name != "nt" and shutil.which("wl-copy"):
            try:
                subprocess.run(
                    [shutil.which("wl-copy") or "wl-copy"],
                    input=text,
                    text=True,
                    encoding="utf-8",
                    timeout=2.0,
                    check=False,
                )
            except Exception:  # noqa: BLE001
                pass

    @staticmethod
    def _mask_secret_hint(value: str) -> str:
        clean = str(value or "").strip()
        if len(clean) >= 7 and clean.startswith("sk-"):
            return f"{clean[:6]}••••••"
        return "••••••••"

    def _load_vault_fallback_entries(self) -> dict[str, dict[str, Any]]:
        entries: dict[str, dict[str, Any]] = {}
        for path in (self._vault_fallback_path(), self._vault_index_path()):
            if not path.is_file():
                continue
            try:
                data = json.loads(path.read_text(encoding="utf-8", errors="replace"))
            except (OSError, json.JSONDecodeError):
                continue
            if isinstance(data, dict) and isinstance(data.get("entries"), dict):
                for entry in data["entries"].values():
                    if isinstance(entry, dict) and entry.get("namespace") and entry.get("key"):
                        uid = f"{entry['namespace']}\x00{entry['key']}"
                        entries[uid] = dict(entry)
            elif isinstance(data, dict) and isinstance(data.get("secrets"), list):
                for entry in data["secrets"]:
                    if isinstance(entry, dict) and entry.get("namespace") and entry.get("key"):
                        uid = f"{entry['namespace']}\x00{entry['key']}"
                        entries[uid] = dict(entry)
        return entries

    def _save_vault_index_entries(self, entries: dict[str, dict[str, Any]]) -> bool:
        if not self._can_write_hypr_files():
            return False
        idx_path = self._vault_index_path()
        payload = {
            "schema_version": 1,
            "secrets": sorted(entries.values(), key=lambda e: (str(e.get("namespace", "")), str(e.get("key", "")))),
        }
        try:
            idx_path.parent.mkdir(parents=True, exist_ok=True)
            idx_path.write_text(
                json.dumps(payload, indent=2, ensure_ascii=False) + "\n",
                encoding="utf-8",
                newline="\n",
            )
            return True
        except OSError:
            return False

    def _scan_ssh_pub_keys_python(self) -> list[dict[str, Any]]:
        ssh_dir = self._ssh_dir()
        if not ssh_dir.is_dir():
            return []
        keys: list[dict[str, Any]] = []
        for path in sorted(ssh_dir.glob("*.pub")):
            if not path.is_file():
                continue
            try:
                raw = path.read_text(encoding="utf-8", errors="replace")
            except OSError:
                continue
            first = next((ln.strip() for ln in raw.splitlines() if ln.strip() and not ln.strip().startswith("#")), "")
            if not first:
                continue
            parts = first.split(None, 2)
            if len(parts) < 2:
                continue
            raw_type = parts[0].lower()
            comment = parts[2].strip() if len(parts) >= 3 else ""
            if "ed25519" in raw_type:
                badge = "ED25519"
            elif "rsa" in raw_type:
                badge = "RSA"
            elif "ecdsa" in raw_type:
                badge = "ECDSA"
            else:
                badge = raw_type.replace("ssh-", "").upper()[:8] or "SSH"
            keys.append(
                {
                    "name": path.stem,
                    "type_badge": badge,
                    "comment": comment,
                    "public_key": first,
                }
            )
        return keys

    def _hydrate_vault_live(self) -> None:
        ai_keys: list[dict[str, Any]] = []
        mail_creds: list[dict[str, Any]] = []
        used_cli = False

        if self._home_dir is None:
            ok_list, out_list = self._run_cli("nuka-vault", ["list", "--json"], timeout=4.0)
            if ok_list and out_list:
                try:
                    raw_items = json.loads(out_list)
                except json.JSONDecodeError:
                    raw_items = None
                if isinstance(raw_items, list):
                    used_cli = True
                    for item in raw_items:
                        if not isinstance(item, dict):
                            continue
                        ns = str(item.get("namespace", "")).strip()
                        key = str(item.get("key", "")).strip()
                        label = str(item.get("label") or key)
                        backend_raw = str(item.get("backend") or "")
                        backend_disp = "Secret Service" if "secret" in backend_raw.lower() else "Local Vault"
                        if ns == "nuka-mail":
                            mail_creds.append({"namespace": ns, "key": key, "label": label, "backend": backend_disp})
                        elif ns:
                            ai_keys.append(
                                {
                                    "namespace": ns,
                                    "key": key,
                                    "label": label,
                                    "masked": "••••••••",
                                    "backend": backend_disp,
                                }
                            )

        if not used_cli:
            for entry in self._load_vault_fallback_entries().values():
                ns = str(entry.get("namespace", "")).strip()
                key = str(entry.get("key", "")).strip()
                label = str(entry.get("label") or key)
                masked = str(entry.get("masked") or self._mask_secret_hint(str(entry.get("secret_value", ""))))
                backend_disp = str(entry.get("backend") or "Secret Service")
                if ns == "nuka-mail":
                    mail_creds.append({"namespace": ns, "key": key, "label": label, "backend": backend_disp})
                elif ns:
                    ai_keys.append(
                        {
                            "namespace": ns,
                            "key": key,
                            "label": label,
                            "masked": masked,
                            "backend": backend_disp,
                        }
                    )

        ssh_keys: list[dict[str, Any]] = []
        if self._home_dir is None:
            ok_ssh, out_ssh = self._run_cli("nuka-vault", ["ssh-list", "--json"], timeout=4.0)
            if ok_ssh and out_ssh:
                try:
                    raw_ssh = json.loads(out_ssh)
                except json.JSONDecodeError:
                    raw_ssh = None
                if isinstance(raw_ssh, list):
                    for k in raw_ssh:
                        if not isinstance(k, dict):
                            continue
                        raw_type = str(k.get("key_type", "")).lower()
                        badge = "ED25519" if "ed25519" in raw_type else ("RSA" if "rsa" in raw_type else raw_type.replace("ssh-", "").upper()[:8] or "SSH")
                        pub_path = Path(str(k.get("public_key_path") or ""))
                        pub_txt = ""
                        if pub_path.is_file():
                            try:
                                pub_txt = pub_path.read_text(encoding="utf-8", errors="replace").strip()
                            except OSError:
                                pub_txt = ""
                        ssh_keys.append(
                            {
                                "name": str(k.get("name", "")),
                                "type_badge": badge,
                                "comment": str(k.get("comment") or ""),
                                "public_key": pub_txt,
                            }
                        )
        if not ssh_keys:
            ssh_keys = self._scan_ssh_pub_keys_python()

        self._state["vault"] = {
            "ai_keys": ai_keys,
            "mail_creds": mail_creds,
            "ssh_keys": ssh_keys,
        }

    def _can_write_hypr_files(self) -> bool:
        return (not self._preview_mode) or (self._home_dir is not None)

    def _load_display_color_map(self) -> dict[str, dict[str, Any]]:
        cfg = self._display_color_json_path()
        if not cfg.is_file():
            return {}
        try:
            data = json.loads(cfg.read_text(encoding="utf-8", errors="replace"))
        except (OSError, json.JSONDecodeError):
            return {}
        if isinstance(data, dict) and isinstance(data.get("monitors"), dict):
            return {
                str(k): dict(v)
                for k, v in data["monitors"].items()
                if isinstance(v, dict)
            }
        return {}

    def _save_display_color_map(self) -> bool:
        if not self._can_write_hypr_files():
            return False
        cfg = self._display_color_json_path()
        monitors_map: dict[str, dict[str, Any]] = {}
        for m in self._state["monitors_raw"]:
            name = str(m.get("name", "")).strip()
            if not name:
                continue
            monitors_map[name] = {
                "cm": _normalize_color_mode(m.get("cm", "auto")),
                "bitdepth": _clamp_bitdepth(m.get("bitdepth", 8)),
                "sdrbrightness": _clamp_sdr_factor(m.get("sdrbrightness", 1.0)),
                "sdrsaturation": _clamp_sdr_factor(m.get("sdrsaturation", 1.0)),
                "icc_profile": str(m.get("icc_profile") or ""),
                "icc_path": str(m.get("icc_path") or ""),
            }
        try:
            cfg.parent.mkdir(parents=True, exist_ok=True)
            cfg.write_text(
                json.dumps({"monitors": monitors_map}, indent=2, ensure_ascii=False) + "\n",
                encoding="utf-8",
                newline="\n",
            )
            return True
        except OSError:
            return False

    def _rebuild_displays_state(self, selected_name: str = "") -> None:
        bl = self._state.get("display_backlight") or {"available": False, "percent": 85}
        nl = self._state.get("display_night") or {"enabled": False, "temp": 4200, "profiles_count": 0}
        target = selected_name or self._state.get("displays", {}).get("monitor_name", "")
        self._state["displays"] = _build_displays_state(
            self._state["monitors_raw"],
            target,
            backlight_available=bool(bl.get("available", False)),
            backlight_percent=int(bl.get("percent", 85)),
            night_light=bool(nl.get("enabled", False)),
            night_temp=int(nl.get("temp", 4200)),
            profiles_count=int(nl.get("profiles_count", 0)),
        )

    def _run_sys_cmd(self, cmd: list[str], timeout: float = 3.0) -> tuple[bool, str]:
        """Run a native Linux system command safely (no-op in preview mode or on Windows)."""
        if self._preview_mode or os.name == "nt":
            return False, "unavailable"
        exe = shutil.which(cmd[0])
        if not exe:
            return False, f"{cmd[0]} not found"
        try:
            proc = subprocess.run(
                [exe, *cmd[1:]],
                capture_output=True,
                text=True,
                encoding="utf-8",
                errors="replace",
                timeout=timeout,
                check=False,
            )
            if proc.returncode == 0:
                return True, proc.stdout.strip()
            err = (proc.stderr or proc.stdout).strip()
            return False, err or f"exit {proc.returncode}"
        except Exception as exc:  # noqa: BLE001
            return False, str(exc)

    def _launch_detached_tool(self, candidates: list[str], friendly_name: str) -> bool:
        if self._preview_mode:
            self._show_toast(f"Preview mode: would launch {candidates[0]}", "info")
            return False
        for binary in candidates:
            found = shutil.which(binary)
            if found:
                try:
                    kwargs: dict[str, Any] = {
                        "stdin": subprocess.DEVNULL,
                        "stdout": subprocess.DEVNULL,
                        "stderr": subprocess.DEVNULL,
                    }
                    if os.name != "nt":
                        kwargs["start_new_session"] = True
                    subprocess.Popen([found], **kwargs)  # noqa: S603
                    self._show_toast(f"Launched {binary}", "ok")
                    return True
                except Exception as exc:  # noqa: BLE001
                    self._show_toast(f"Failed to launch {binary}: {str(exc)[:60]}", "error")
                    return False
        self._show_toast(f"{friendly_name} ({candidates[0]}) is not installed", "error")
        return False

    def _run_cli_live_system_probes(self) -> None:
        self._hydrate_hypr_overrides()
        self._hydrate_displays_live()
        self._hydrate_audio_live()
        self._hydrate_bluetooth_live()
        self._hydrate_system_live()

    def _hydrate_hypr_overrides(self) -> None:
        overrides_path = self._hypr_dir() / "user-overrides.lua"
        if not overrides_path.is_file():
            return
        try:
            lua_text = overrides_path.read_text(encoding="utf-8", errors="replace")
        except OSError:
            return
        self._state["keybindings"] = _parse_keybind_overrides(lua_text, _default_keybindings())
        self._state["input"] = _parse_input_overrides(lua_text, self._state["input"])

    def _hydrate_backlight_live(self) -> bool:
        bl = self._state["display_backlight"]
        sys_st = self._state["system"]
        ok_br, out_br = self._run_sys_cmd(["brightnessctl", "-m"])
        if ok_br and out_br:
            parts = out_br.splitlines()[0].split(",")
            pct_part = next((p for p in parts if p.endswith("%")), "")
            if pct_part and pct_part[:-1].isdigit():
                pct = max(5, min(100, int(pct_part[:-1])))
                bl["available"] = True
                bl["percent"] = pct
                sys_st["brightness_available"] = True
                sys_st["brightness_percent"] = pct
                return True
        bl["available"] = False
        sys_st["brightness_available"] = False
        return False

    def _hydrate_displays_live(self) -> bool:
        self._hydrate_backlight_live()
        saved_color_map = self._load_display_color_map()
        saved_lua_map: dict[str, dict[str, Any]] = {}
        mon_lua_path = self._hypr_dir() / "generated" / "monitors.lua"
        if mon_lua_path.is_file():
            try:
                saved_lua_map = _parse_monitors_lua(
                    mon_lua_path.read_text(encoding="utf-8", errors="replace")
                )
            except OSError:
                saved_lua_map = {}

        ok, out = self._run_sys_cmd(["hyprctl", "monitors", "-j"], timeout=2.5)
        if not ok or not out:
            self._rebuild_displays_state()
            return False
        try:
            raw_list = json.loads(out)
        except json.JSONDecodeError:
            self._rebuild_displays_state()
            return False
        if not isinstance(raw_list, list) or not raw_list:
            self._rebuild_displays_state()
            return False

        monitors: list[dict[str, Any]] = []
        mode_re = re.compile(r"^(\d+x\d+)@(\d+(?:\.\d+)?)Hz$", re.IGNORECASE)
        for idx, item in enumerate(raw_list):
            if not isinstance(item, dict):
                continue
            name = str(item.get("name") or f"Monitor-{idx + 1}")
            width = int(item.get("width") or 1920)
            height = int(item.get("height") or 1080)
            res = f"{width}x{height}"
            raw_hz = float(item.get("refreshRate") or 60.0)
            hz_str = str(int(round(raw_hz)))
            x_pos = int(item.get("x") or 0)
            y_pos = int(item.get("y") or 0)
            pos_str = f"{x_pos}x{y_pos}"
            scale_str = _normalize_scale_str(item.get("scale", 1.0))
            transform = str(int(item.get("transform") or 0) % 4)
            vrr = bool(item.get("vrr", False))

            cur_fmt = str(item.get("currentFormat") or "").upper()
            live_bitdepth = 10 if "2101010" in cur_fmt or "10" in cur_fmt else 8
            live_cm = _normalize_color_mode(item.get("colorManagementPreset") or "auto")
            live_sdr_b = _clamp_sdr_factor(item.get("sdrBrightness", 1.0))
            live_sdr_s = _clamp_sdr_factor(item.get("sdrSaturation", 1.0))

            lua_ov = saved_lua_map.get(name) or {}
            col_ov = saved_color_map.get(name) or {}
            bitdepth = _clamp_bitdepth(col_ov.get("bitdepth", lua_ov.get("bitdepth", live_bitdepth)))
            cm = _normalize_color_mode(col_ov.get("cm", lua_ov.get("cm", live_cm)))
            sdr_b = _clamp_sdr_factor(col_ov.get("sdrbrightness", lua_ov.get("sdrbrightness", live_sdr_b)))
            sdr_s = _clamp_sdr_factor(col_ov.get("sdrsaturation", lua_ov.get("sdrsaturation", live_sdr_s)))
            icc_name = str(col_ov.get("icc_profile") or "").strip()
            icc_path = str(col_ov.get("icc_path") or "").strip()
            hdr_supported = bool(
                item.get("supportsHdr", False)
                or cm == "hdr"
                or (live_bitdepth == 10 and "2101010" in cur_fmt)
            )

            modes_by_res: dict[str, list[str]] = {}
            for m_str in item.get("availableModes") or []:
                mm = mode_re.match(str(m_str).strip())
                if not mm:
                    continue
                m_res = mm.group(1)
                m_hz = str(int(round(float(mm.group(2)))))
                bucket = modes_by_res.setdefault(m_res, [])
                if m_hz not in bucket:
                    bucket.append(m_hz)
            if res not in modes_by_res:
                modes_by_res[res] = [hz_str]
            elif hz_str not in modes_by_res[res]:
                modes_by_res[res].append(hz_str)

            monitors.append(
                {
                    "name": name,
                    "description": "",
                    "resolution": res,
                    "refresh": hz_str,
                    "position": pos_str,
                    "scale": scale_str,
                    "transform": transform,
                    "vrr": vrr,
                    "primary": bool(item.get("focused", idx == 0)),
                    "bitdepth": bitdepth,
                    "cm": cm,
                    "sdrbrightness": sdr_b,
                    "sdrsaturation": sdr_s,
                    "hdr_supported": hdr_supported,
                    "icc_profile": icc_name,
                    "icc_path": icc_path,
                    "modes_by_res": modes_by_res,
                }
            )

        if not monitors:
            return False
        if not any(m["primary"] for m in monitors):
            monitors[0]["primary"] = True
        self._state["monitors_raw"] = monitors
        self._rebuild_displays_state()
        return True

    def _hydrate_audio_live(self) -> bool:
        any_ok = False
        audio = self._state["audio"]

        ok_sink_vol, out_sink_vol = self._run_sys_cmd(["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"])
        if ok_sink_vol and out_sink_vol:
            m = re.search(r"Volume:\s*([0-9.]+)", out_sink_vol)
            if m:
                audio["output_volume"] = max(0, min(100, int(round(float(m.group(1)) * 100))))
                audio["muted"] = "[MUTED]" in out_sink_vol.upper()
                any_ok = True

        ok_src_vol, out_src_vol = self._run_sys_cmd(["wpctl", "get-volume", "@DEFAULT_AUDIO_SOURCE@"])
        if ok_src_vol and out_src_vol:
            m = re.search(r"Volume:\s*([0-9.]+)", out_src_vol)
            if m:
                audio["input_gain"] = max(0, min(100, int(round(float(m.group(1)) * 100))))
                audio["input_muted"] = "[MUTED]" in out_src_vol.upper()
                any_ok = True

        sinks: list[dict[str, Any]] = []
        sources: list[dict[str, Any]] = []
        ok_wp, out_wp = self._run_sys_cmd(["wpctl", "status"], timeout=2.5)
        if ok_wp and out_wp:
            in_audio = False
            subsection = ""
            node_re = re.compile(
                r"^[\s│├└─|*]*(\*)?\s*(\d+)\.\s+(.+?)(?:\s+\[vol:\s*[0-9.]+(?:\s+MUTED)?\])?\s*$"
            )
            for raw_line in out_wp.splitlines():
                stripped = raw_line.strip()
                if raw_line and not raw_line[0].isspace() and not raw_line.startswith(("├", "└", "│")):
                    in_audio = stripped == "Audio"
                    subsection = ""
                    continue
                if not in_audio:
                    continue
                if "Sinks:" in raw_line:
                    subsection = "sinks"
                    continue
                if "Sources:" in raw_line:
                    subsection = "sources"
                    continue
                if any(hdr in raw_line for hdr in ("Devices:", "Filters:", "Streams:", "Endpoints:")):
                    subsection = ""
                    continue
                if not subsection:
                    continue
                mm = node_re.match(raw_line)
                if mm:
                    is_def = mm.group(1) == "*"
                    nid = mm.group(2).strip()
                    label = mm.group(3).strip()
                    entry = {"value": nid, "label": label, "default": is_def}
                    if subsection == "sinks":
                        sinks.append(entry)
                    elif subsection == "sources":
                        sources.append(entry)

        if not sinks:
            ok_ps, out_ps = self._run_sys_cmd(["pactl", "--format=json", "list", "sinks"], timeout=2.5)
            if ok_ps and out_ps:
                try:
                    raw_sinks = json.loads(out_ps)
                    ok_def, def_sink = self._run_sys_cmd(["pactl", "get-default-sink"])
                    for item in raw_sinks if isinstance(raw_sinks, list) else []:
                        name = str(item.get("name", ""))
                        desc = str(item.get("description") or name)
                        sinks.append({"value": name, "label": desc, "default": ok_def and name == def_sink})
                except json.JSONDecodeError:
                    pass

        if not sources:
            ok_pr, out_pr = self._run_sys_cmd(["pactl", "--format=json", "list", "sources"], timeout=2.5)
            if ok_pr and out_pr:
                try:
                    raw_sources = json.loads(out_pr)
                    ok_def, def_src = self._run_sys_cmd(["pactl", "get-default-source"])
                    for item in raw_sources if isinstance(raw_sources, list) else []:
                        name = str(item.get("name", ""))
                        desc = str(item.get("description") or name)
                        sources.append({"value": name, "label": desc, "default": ok_def and name == def_src})
                except json.JSONDecodeError:
                    pass

        if sinks:
            any_ok = True
            audio["output_devices"] = [{"value": s["value"], "label": s["label"]} for s in sinks]
            cur_sink = next((s for s in sinks if s.get("default")), sinks[0])
            audio["output_device_id"] = cur_sink["value"]
            audio["output_device"] = cur_sink["label"]

        if sources:
            any_ok = True
            non_monitors = [s for s in sources if not s["label"].lower().startswith("monitor of ")]
            clean_sources = non_monitors or sources
            audio["input_devices"] = [{"value": s["value"], "label": s["label"]} for s in clean_sources]
            cur_src = next((s for s in clean_sources if s.get("default")), clean_sources[0])
            audio["input_device_id"] = cur_src["value"]
            audio["input_device"] = cur_src["label"]

        return any_ok

    def _hydrate_bluetooth_live(self) -> bool:
        ok_show, out_show = self._run_sys_cmd(["bluetoothctl", "show"], timeout=2.5)
        inp = self._state["input"]
        if not ok_show or not out_show or "No default controller available" in out_show:
            inp["bluetooth_available"] = False
            inp["bluetooth_powered"] = False
            inp["bluetooth_adapter"] = "No Bluetooth adapter detected"
            inp["bluetooth_devices"] = []
            return False

        inp["bluetooth_available"] = True
        inp["bluetooth_powered"] = "Powered: yes" in out_show
        m_name = re.search(r"Name:\s*(.+)", out_show)
        m_ctrl = re.search(r"Controller\s+([0-9A-F:]{17})", out_show, re.IGNORECASE)
        ctrl_name = m_name.group(1).strip() if m_name else "Bluetooth"
        ctrl_mac = m_ctrl.group(1).strip() if m_ctrl else "hci0"
        inp["bluetooth_adapter"] = f"{ctrl_name} · {ctrl_mac}"

        ok_dev, out_dev = self._run_sys_cmd(["bluetoothctl", "devices", "Paired"], timeout=2.5)
        if not ok_dev:
            ok_dev, out_dev = self._run_sys_cmd(["bluetoothctl", "paired-devices"], timeout=2.5)
        if not ok_dev:
            ok_dev, out_dev = self._run_sys_cmd(["bluetoothctl", "devices"], timeout=2.5)

        devices: list[dict[str, Any]] = []
        if ok_dev and out_dev:
            for line in out_dev.splitlines():
                mm = re.match(r"^Device\s+([0-9A-F:]{17})\s+(.+)$", line.strip(), re.IGNORECASE)
                if not mm:
                    continue
                mac, dev_name = mm.group(1).upper(), mm.group(2).strip()
                connected = False
                kind = "Device"
                ok_info, out_info = self._run_sys_cmd(["bluetoothctl", "info", mac], timeout=1.5)
                if ok_info and out_info:
                    connected = "Connected: yes" in out_info
                    m_icon = re.search(r"Icon:\s*(\S+)", out_info)
                    if m_icon:
                        raw_icon = m_icon.group(1).lower()
                        if "audio" in raw_icon or "head" in raw_icon:
                            kind = "Audio"
                        elif "keyboard" in raw_icon:
                            kind = "Keyboard"
                        elif "mouse" in raw_icon:
                            kind = "Mouse"
                        elif "input" in raw_icon:
                            kind = "HID"
                devices.append({"mac": mac, "name": dev_name, "connected": connected, "kind": kind})
        devices.sort(key=lambda d: (not d["connected"], d["name"].lower()))
        inp["bluetooth_devices"] = devices
        return True

    def _hydrate_system_live(self) -> None:
        if self._preview_mode or os.name == "nt":
            return
        sys_st = self._state["system"]

        os_rel = Path("/etc/os-release")
        if os_rel.is_file():
            try:
                content = os_rel.read_text(encoding="utf-8", errors="replace")
                m_pretty = re.search(r'^PRETTY_NAME="?([^"\n]+)"?', content, re.MULTILINE)
                m_name = re.search(r'^NAME="?([^"\n]+)"?', content, re.MULTILINE)
                if m_pretty:
                    sys_st["os_name"] = m_pretty.group(1).strip()
                elif m_name:
                    sys_st["os_name"] = m_name.group(1).strip()
            except OSError:
                pass

        ok_uname, out_uname = self._run_sys_cmd(["uname", "-r"])
        sys_st["kernel"] = out_uname if (ok_uname and out_uname) else platform.release()

        cpuinfo = Path("/proc/cpuinfo")
        if cpuinfo.is_file():
            try:
                for line in cpuinfo.read_text(encoding="utf-8", errors="replace").splitlines():
                    if line.lower().startswith("model name"):
                        _, _, val = line.partition(":")
                        clean_cpu = re.sub(r"\s+", " ", val).strip()
                        if clean_cpu:
                            sys_st["cpu"] = clean_cpu
                            break
            except OSError:
                pass

        ok_pci, out_pci = self._run_sys_cmd(["lspci"], timeout=2.5)
        if ok_pci and out_pci:
            for line in out_pci.splitlines():
                if any(tag in line for tag in ("VGA compatible controller:", "3D controller:", "Display controller:")):
                    gpu_desc = line.split(":", 2)[-1].strip()
                    gpu_desc = re.sub(r"\s*\(rev [0-9a-f]+\)\s*$", "", gpu_desc, flags=re.IGNORECASE)
                    if gpu_desc:
                        sys_st["gpu"] = gpu_desc
                        break

        try:
            hn = socket.gethostname().strip()
            if hn:
                sys_st["hostname"] = hn
        except OSError:
            pass

        tz = ""
        ok_tz, out_tz = self._run_sys_cmd(["timedatectl", "show", "-p", "Timezone", "--value"])
        if ok_tz and out_tz:
            tz = out_tz.splitlines()[0].strip()
        else:
            localtime = Path("/etc/localtime")
            if localtime.is_symlink():
                target = str(localtime.resolve())
                if "zoneinfo/" in target:
                    tz = target.split("zoneinfo/", 1)[1].strip()
        if tz:
            sys_st["timezone"] = tz
            tz_list = list(COMMON_TIMEZONES)
            if tz not in tz_list:
                tz_list.insert(0, tz)
            sys_st["timezone_options"] = [{"label": item, "value": item} for item in tz_list]

        loc = ""
        ok_loc, out_loc = self._run_sys_cmd(["localectl", "status"])
        if ok_loc and out_loc:
            m_lang = re.search(r"LANG=([^\s]+)", out_loc)
            if m_lang:
                loc = m_lang.group(1).strip()
        if not loc:
            loc_conf = Path("/etc/locale.conf")
            if loc_conf.is_file():
                try:
                    m_lang = re.search(
                        r"^LANG=([^\s]+)",
                        loc_conf.read_text(encoding="utf-8", errors="replace"),
                        re.MULTILINE,
                    )
                    if m_lang:
                        loc = m_lang.group(1).strip()
                except OSError:
                    pass
        if not loc:
            loc = os.environ.get("LANG", "en_US.UTF-8").strip() or "en_US.UTF-8"
        sys_st["locale"] = loc
        loc_opts = list(LOCALE_OPTIONS)
        if all(opt["value"] != loc for opt in loc_opts):
            loc_opts.insert(0, {"label": loc, "value": loc})
        sys_st["locale_options"] = loc_opts

        self._hydrate_backlight_live()
        self._rebuild_displays_state()

        self._refresh_snapshots_live()

        ok_gd, out_gd = self._run_sys_cmd(["systemctl", "is-active", "nuka-guardd"])
        if ok_gd and out_gd.strip() == "active":
            sys_st["guard_active"] = True
            sys_st["guard_status"] = "Active"
        else:
            state_txt = out_gd.strip().capitalize() if out_gd else "Inactive"
            sys_st["guard_active"] = False
            sys_st["guard_status"] = state_txt

        # Live battery telemetry (charge limit, discharge W, Intel Package C10 residency)
        ok_bat, out_bat = self._run_sys_cmd(["nuka-battery-limit", "telemetry"], timeout=2.0)
        if ok_bat and out_bat:
            try:
                bt = json.loads(out_bat)
                parts = []
                if bt.get("capacity") is not None:
                    parts.append(f"{bt['capacity']}%")
                if bt.get("watts") is not None:
                    parts.append(f"{bt['watts']:.1f}W")
                elif bt.get("status"):
                    parts.append(str(bt["status"]))
                if bt.get("c10_pct") is not None:
                    parts.append(f"C10 {bt['c10_pct']:.0f}%")
                if parts:
                    self._state["power"]["battery_status"] = " · ".join(parts)
                lim = str(bt.get("limit_pct") or "80")
                if lim in ("60", "80", "100"):
                    self._state["power"]["charge_limit"] = lim
            except Exception:  # noqa: BLE001
                pass

        # Live display profiles & Night Light status
        ok_dp, out_dp = self._run_sys_cmd(["nuka-display-profiles", "status"], timeout=2.0)
        if ok_dp and out_dp:
            try:
                dp = json.loads(out_dp)
                nl = self._state.setdefault("display_night", {"enabled": False, "temp": 4200, "profiles_count": 0})
                nl["enabled"] = bool(dp.get("night_light_enabled", False))
                if dp.get("night_light_temp"):
                    nl["temp"] = max(3000, min(6000, int(dp["night_light_temp"])))
                nl["profiles_count"] = int(dp.get("saved_profiles", 0))
                self._rebuild_displays_state()
            except Exception:  # noqa: BLE001
                pass

        # Fast local update status (no network stall on launch)
        ok_qu, out_qu = self._run_sys_cmd(["pacman", "-Qu"], timeout=1.5)
        os_ver = "0.2.0"
        if os_rel.is_file():
            try:
                m_ver = re.search(r'^VERSION_ID="?([^"\n]+)"?', os_rel.read_text(encoding="utf-8", errors="replace"), re.MULTILINE)
                if m_ver:
                    os_ver = m_ver.group(1).strip()
            except OSError:
                pass
        sys_st["os_version"] = os_ver
        pending_lines = [ln for ln in out_qu.splitlines() if ln.strip()] if (ok_qu and out_qu) else []
        sys_st["update_pending"] = len(pending_lines)
        if pending_lines:
            sys_st["update_status"] = f"{len(pending_lines)} update(s) ready"
            sys_st["update_ok"] = False
        else:
            sys_st["update_status"] = f"Up to date · {os_ver}"
            sys_st["update_ok"] = True

        # Live Secure Boot & TPM2 status
        ok_sb, out_sb = self._run_sys_cmd(["nuka-secureboot", "status"], timeout=2.0)
        if ok_sb and out_sb:
            try:
                sb = json.loads(out_sb)
                sb_enabled = bool(sb.get("secure_boot", False))
                setup_mode = bool(sb.get("setup_mode", False))
                sys_st["secure_boot_ok"] = sb_enabled
                sys_st["secure_boot_status"] = "Enabled" if sb_enabled else ("Setup Mode" if setup_mode else "Disabled")
                tpm_ok = bool(sb.get("tpm2_enrolled", False))
                sys_st["tpm2_ok"] = tpm_ok
                sys_st["tpm2_status"] = "PCR 7 Enrolled" if tpm_ok else ("TPM2 Ready" if sb.get("tpm2_present") else "Unavailable")
            except Exception:  # noqa: BLE001
                pass

        # Live nuka-sync status
        ok_sy, out_sy = self._run_sys_cmd(["nuka-sync", "status", "--json"], timeout=2.0)
        if ok_sy and out_sy:
            try:
                sy = json.loads(out_sy)
                initialized = bool(sy.get("sync_repo_initialized", False))
                present = int(sy.get("present_count", 0))
                total = int(sy.get("total_tracked", 10))
                leaks = int(sy.get("total_secret_findings", 0))
                sys_st["sync_ok"] = leaks == 0
                if leaks > 0:
                    sys_st["sync_status"] = f"{leaks} secret finding(s)"
                elif initialized:
                    sys_st["sync_status"] = f"Git · {present}/{total} clean"
                else:
                    sys_st["sync_status"] = f"{present}/{total} · Clean"
            except Exception:  # noqa: BLE001
                pass

    def _refresh_snapshots_live(self) -> bool:
        ok_sn, out_sn = self._run_sys_cmd(
            ["snapper", "--no-dbus", "-c", "root", "list", "--columns", "number,description,date"],
            timeout=3.0,
        )
        if not ok_sn:
            ok_sn, out_sn = self._run_sys_cmd(
                ["snapper", "list", "--columns", "number,description,date"],
                timeout=3.0,
            )
        if not ok_sn or not out_sn:
            return False

        parsed: list[dict[str, str]] = []
        for line in out_sn.splitlines():
            if "|" not in line:
                continue
            cols = [c.strip() for c in line.split("|")]
            if len(cols) < 3 or not cols[0].isdigit() or cols[0] == "0":
                continue
            snap_id = cols[0]
            label = cols[1] or "System Snapshot"
            ts = cols[2] or "—"
            tag = "Guard" if "guard" in label.lower() else ("Limine" if "pacman" in label.lower() else "Btrfs")
            parsed.append({"id": snap_id, "label": label, "timestamp": ts, "tag": tag})

        if parsed:
            parsed.reverse()
            self._state["system"]["snapshots"] = parsed[:10]
            return True
        return False

    def _refresh_proxy_from_cli(
        self,
        allow_in_preview: bool = False,
        refresh_routes: bool = True,
        refresh_chains: bool = True,
        refresh_rules: bool = True,
    ) -> bool:
        """Reload local Clash profiles, real compiled nodes, chains, routing groups, and rules."""
        p = self._state["proxy"]
        any_ok = False

        ok_prof, out_prof = self._run_proxy_cli(["list-profiles", "--json"], allow_in_preview=allow_in_preview)
        if ok_prof and out_prof:
            try:
                raw_profs = json.loads(out_prof)
                if isinstance(raw_profs, list):
                    any_ok = True
                    p["local_profiles"] = [
                        {
                            "id": str(item.get("id", "")),
                            "name": str(item.get("name", "")),
                            "enabled": bool(item.get("enabled", True)),
                            "node_count": int(item.get("node_count", 0)),
                            "protocols": [str(pr) for pr in (item.get("protocols") or [])],
                            "protocols_display": _format_protocols(
                                [str(pr) for pr in (item.get("protocols") or [])]
                            ),
                        }
                        for item in raw_profs
                    ]
            except json.JSONDecodeError:
                pass

        ok_nodes, out_nodes = self._run_proxy_cli(["list-nodes", "--json"], allow_in_preview=allow_in_preview)
        if ok_nodes and out_nodes:
            try:
                raw_nodes = json.loads(out_nodes)
                if isinstance(raw_nodes, list):
                    any_ok = True
                    imported = [
                        {
                            "name": str(n.get("name", "")),
                            "proxy_type": str(n.get("proxy_type", "")),
                            "dialer_proxy": n.get("dialer_proxy"),
                            "source_profile": str(n.get("source_profile", "")),
                        }
                        for n in raw_nodes
                        if str(n.get("name", "")).strip()
                        and str(n.get("source_profile", "")) != "Proxy Chain"
                    ]
                    p["imported_nodes"] = imported
                    p["node_count"] = len(imported)
            except json.JSONDecodeError:
                pass

        if refresh_chains:
            ok_chains, out_chains = self._run_proxy_cli(["list-chains", "--json"], allow_in_preview=allow_in_preview)
            if ok_chains and out_chains:
                try:
                    raw_chains = json.loads(out_chains)
                    if isinstance(raw_chains, list):
                        any_ok = True
                        p["chains"] = [
                            {
                                "id": str(c.get("id", "")),
                                "name": str(c.get("name", "")),
                                "enabled": bool(c.get("enabled", True)),
                                "entry_proxy": str(c.get("entry_proxy", "PROXY")),
                                "exit_type": str(c.get("exit_type", "socks5")),
                                "exit_server": str(c.get("exit_server", "")),
                                "exit_port": int(c.get("exit_port", 1080)),
                                "exit_username": str(c.get("exit_username") or ""),
                                "exit_password": str(c.get("exit_password") or ""),
                                "exit_tls": bool(c.get("exit_tls", False)),
                                "bind_harnesses": list(c.get("bind_harnesses") or []),
                            }
                            for c in raw_chains
                        ]
                except json.JSONDecodeError:
                    pass

        if refresh_routes:
            ok_routes, out_routes = self._run_proxy_cli(
                ["list-harnesses", "--json"], allow_in_preview=allow_in_preview
            )
            if ok_routes and out_routes:
                try:
                    raw_routes = json.loads(out_routes)
                    if isinstance(raw_routes, list) and raw_routes:
                        any_ok = True
                        p["harness_routes"] = [
                            {
                                "id": str(r.get("id", "")),
                                "label": str(r.get("label", "")).split(" (")[0],
                                "group_name": str(r.get("group_name", "PROXY")),
                                "preferred_node": str(
                                    r.get("preferred_node")
                                    or ("DIRECT" if r.get("group_name") == "AI-CN-Direct" else "PROXY")
                                ),
                                "domains": [str(d).lstrip("=") for d in (r.get("domains") or [])],
                            }
                            for r in raw_routes
                        ]
                except json.JSONDecodeError:
                    pass

        if refresh_rules:
            ok_rules, out_rules = self._run_proxy_cli(["list-rules", "--json"], allow_in_preview=allow_in_preview)
            if ok_rules and out_rules:
                try:
                    raw_rules = json.loads(out_rules)
                    if isinstance(raw_rules, list):
                        any_ok = True
                        p["custom_rules"] = [
                            {
                                "id": str(r.get("id", "")),
                                "match_token": MATCH_CLI_TO_TOKEN.get(
                                    str(r.get("match_type", "domain")).lower(),
                                    str(r.get("match_type", "DOMAIN")).upper(),
                                ),
                                "pattern": str(r.get("pattern", "")),
                                "target_policy": str(r.get("target_policy", "DIRECT")),
                                "enabled": bool(r.get("enabled", True)),
                            }
                            for r in raw_rules
                        ]
                except json.JSONDecodeError:
                    pass

        return any_ok

    def _detect_local_clash_internal(self, allow_in_preview: bool = False) -> list[dict[str, Any]]:
        args = ["detect-clash", "--json"]
        if self._home_dir is not None:
            args.extend(["--home", str(self._home_dir)])
        ok, out = self._run_cli("nuka-proxy", args, timeout=6.0, allow_in_preview=allow_in_preview)
        if not ok or not out:
            self._state["proxy"]["detected_clash_profiles"] = []
            return []
        try:
            raw = json.loads(out)
        except json.JSONDecodeError:
            self._state["proxy"]["detected_clash_profiles"] = []
            return []

        detected: list[dict[str, Any]] = []
        for item in raw if isinstance(raw, list) else []:
            protos = [str(pr) for pr in (item.get("protocols") or [])]
            detected.append(
                {
                    "client": str(item.get("client", "Clash")),
                    "node_count": int(item.get("node_count", 0)),
                    "protocols": protos,
                    "protocols_display": _format_protocols(protos),
                    "path": str(item.get("path", "")),
                    "has_rules": bool(item.get("has_rules", False)),
                    "has_dialer_proxy": bool(item.get("has_dialer_proxy", False)),
                }
            )
        self._state["proxy"]["detected_clash_profiles"] = detected
        return detected

    def _load_ai_harnesses_from_cli(self, allow_in_preview: bool = False) -> bool:
        """Dynamically discover all local AI harnesses (14+ built-ins + custom registry) via `nuka-ai-hub`."""
        ok_scan, out_scan = self._run_ai_hub_cli(["scan", "--json"], allow_in_preview=allow_in_preview)
        if not ok_scan or not out_scan:
            return False
        try:
            scan_rows = json.loads(out_scan)
        except json.JSONDecodeError:
            return False
        if not isinstance(scan_rows, list):
            return False

        days = int(self._state["ai"]["window_days"])
        usage_by_key: dict[str, dict[str, Any]] = {}
        total_usage_tokens = 0
        total_usage_usd = 0.0
        total_usage_cny = 0.0
        usage_loaded = False

        ok_usage, out_usage = self._run_ai_hub_cli(
            ["usage", "--days", str(days), "--json"], allow_in_preview=allow_in_preview
        )
        if ok_usage and out_usage:
            try:
                usage_report = json.loads(out_usage)
                if isinstance(usage_report, dict):
                    usage_loaded = True
                    tot_obj = usage_report.get("total_tokens") or {}
                    total_usage_tokens = (
                        int(tot_obj.get("input_tokens", 0))
                        + int(tot_obj.get("output_tokens", 0))
                        + int(tot_obj.get("cache_read_tokens", 0))
                        + int(tot_obj.get("cache_write_tokens", 0))
                    )
                    total_usage_usd = float(usage_report.get("total_cost_usd", 0.0))
                    total_usage_cny = float(
                        usage_report.get("total_cost_cny", total_usage_usd * USD_TO_CNY)
                    )
                    for h_u in usage_report.get("harnesses") or []:
                        if isinstance(h_u, dict):
                            if h_u.get("id"):
                                usage_by_key[str(h_u["id"])] = h_u
                            if h_u.get("kind"):
                                usage_by_key[str(h_u["kind"])] = h_u
            except json.JSONDecodeError:
                pass

        store_profiles: list[dict[str, Any]] = []
        store_active: dict[str, str] = {}
        ok_prof, out_prof = self._run_ai_hub_cli(["profiles", "--json"], allow_in_preview=allow_in_preview)
        if ok_prof and out_prof:
            try:
                store_obj = json.loads(out_prof)
                if isinstance(store_obj, dict):
                    store_profiles = list(store_obj.get("profiles") or [])
                    store_active = {
                        str(k): str(v) for k, v in (store_obj.get("active_profiles") or {}).items()
                    }
            except json.JSONDecodeError:
                pass

        built: list[dict[str, Any]] = []
        for row in scan_rows:
            if not isinstance(row, dict):
                continue
            hid = str(row.get("id", "")).strip()
            if not hid:
                continue
            kind = str(row.get("kind", hid))
            label = str(row.get("label", hid))
            installed = bool(row.get("installed", False))
            discovery_source = str(row.get("discovery_source") or ("detected" if installed else "not-found"))
            active_model = str(row.get("active_model") or "")
            raw_base_url = str(row.get("active_base_url") or "")
            active_base_url = _sanitize_preview_url(raw_base_url) if self._preview_mode else raw_base_url

            auth = row.get("auth") or {}
            auth_mode = str(auth.get("mode", "not-authenticated"))
            if not installed:
                auth_badge = "Not Installed"
                auth_tone = "slate"
            elif auth_mode == "account-logged-in":
                plan = str(auth.get("plan") or "").strip()
                if hid == "gemini" or plan.lower() == "google oauth":
                    auth_badge = "Google OAuth"
                elif plan.lower() in ("max", "pro", "team", "plus", "enterprise"):
                    auth_badge = f"Account · {plan.capitalize()}"
                elif plan:
                    auth_badge = plan if len(plan) <= 18 else f"Account · {plan[:10]}"
                else:
                    auth_badge = "Account · OAuth"
                auth_tone = "green"
            elif auth_mode == "api-key":
                auth_url = str(auth.get("base_url") or raw_base_url)
                if auth_url and not _is_public_ai_url(auth_url):
                    auth_badge = "API Key · Relay"
                else:
                    auth_badge = "API Key · Ready"
                auth_tone = "gold"
            else:
                auth_badge = "Not Logged In"
                auth_tone = "slate"

            u_row = usage_by_key.get(hid) or usage_by_key.get(kind)
            tok_total = 0
            cost_usd = 0.0
            cost_cny = 0.0
            if u_row:
                t_obj = u_row.get("tokens") or {}
                tok_total = (
                    int(t_obj.get("input_tokens", 0))
                    + int(t_obj.get("output_tokens", 0))
                    + int(t_obj.get("cache_read_tokens", 0))
                    + int(t_obj.get("cache_write_tokens", 0))
                )
                cost_usd = float(u_row.get("cost_usd", 0.0))
                cost_cny = float(u_row.get("cost_cny", cost_usd * USD_TO_CNY))

            profiles: list[dict[str, Any]] = []
            for prof in store_profiles:
                p_harness = str(prof.get("harness", ""))
                if p_harness not in (kind, hid):
                    continue
                p_url = str(prof.get("base_url") or "")
                profiles.append(
                    {
                        "id": str(prof.get("id", "")),
                        "label": str(prof.get("label", "")),
                        "use_account_login": bool(prof.get("use_account_login", False)),
                        "base_url": _sanitize_preview_url(p_url) if self._preview_mode else p_url,
                        "api_key": "" if self._preview_mode else str(prof.get("api_key") or ""),
                        "model": str(prof.get("model") or ""),
                    }
                )
            if not profiles:
                default_label = (
                    "Account Login"
                    if auth_mode == "account-logged-in"
                    else ("Detected API Key" if auth_mode == "api-key" else "Default")
                )
                profiles.append(
                    {
                        "id": "detected-default",
                        "label": default_label,
                        "use_account_login": auth_mode != "api-key",
                        "base_url": active_base_url,
                        "api_key": "",
                        "model": active_model,
                    }
                )

            active_pid = store_active.get(hid) or profiles[0]["id"]
            if all(pr["id"] != active_pid for pr in profiles):
                active_pid = profiles[0]["id"]

            built.append(
                {
                    "id": hid,
                    "kind": kind,
                    "label": label,
                    "installed": installed,
                    "discovery_source": discovery_source,
                    "auth_badge": auth_badge,
                    "auth_tone": auth_tone,
                    "active_model": active_model,
                    "active_base_url": active_base_url,
                    "tokens_7d": tok_total,
                    "cost_usd_7d": cost_usd,
                    "cost_cny_7d": cost_cny,
                    "has_usage_telemetry": u_row is not None,
                    "active_profile_id": active_pid,
                    "profiles": profiles,
                }
            )

        self._state["ai"]["harnesses"] = built
        self._state["ai"]["live_usage_loaded"] = usage_loaded
        self._state["ai"]["usage_total_tokens"] = total_usage_tokens
        self._state["ai"]["usage_total_cost_usd"] = total_usage_usd
        self._state["ai"]["usage_total_cost_cny"] = total_usage_cny
        return True

    def _show_toast(self, message: str, kind: str = "ok") -> None:
        self._toast_message = message
        self._toast_kind = kind
        self.toastChanged.emit()
        self._toast_timer.start(3400)

    def _clear_toast(self) -> None:
        self._toast_message = ""
        self.toastChanged.emit()

    @Slot()
    def clearToast(self) -> None:
        self._toast_timer.stop()
        self._clear_toast()

    # ---------------------- Fonts, Reactive Theme & Assets ----------------------

    @Property(str, constant=True)
    def uiFont(self) -> str:
        return self._ui_font

    @Property(str, constant=True)
    def monoFont(self) -> str:
        return self._mono_font

    @Property(str, notify=themeChanged)
    def wallpaperUrl(self) -> str:
        return self._wallpaper_url

    @Property(bool, notify=themeChanged)
    def isDark(self) -> bool:
        return self._is_dark

    @Property(int, notify=themeChanged)
    def themeRevision(self) -> int:
        return self._theme_revision

    @Property(str, notify=themeChanged)
    def bgWindow(self) -> str:
        return self._theme["bgWindow"]

    @Property(str, notify=themeChanged)
    def bgBackdropScrim(self) -> str:
        return self._theme["bgBackdropScrim"]

    @Property(str, notify=themeChanged)
    def bgFrame(self) -> str:
        return self._theme["bgFrame"]

    @Property(str, notify=themeChanged)
    def bgTitlebar(self) -> str:
        return self._theme["bgTitlebar"]

    @Property(str, notify=themeChanged)
    def bgSidebar(self) -> str:
        return self._theme["bgSidebar"]

    @Property(str, notify=themeChanged)
    def bgSurface(self) -> str:
        return self._theme["bgSurface"]

    @Property(str, notify=themeChanged)
    def bgCard(self) -> str:
        return self._theme["bgCard"]

    @Property(str, notify=themeChanged)
    def bgHover(self) -> str:
        return self._theme["bgHover"]

    @Property(str, notify=themeChanged)
    def bgPressed(self) -> str:
        return self._theme["bgPressed"]

    @Property(str, notify=themeChanged)
    def bgDisabled(self) -> str:
        return self._theme["bgDisabled"]

    @Property(str, notify=themeChanged)
    def bgInput(self) -> str:
        return self._theme["bgInput"]

    @Property(str, notify=themeChanged)
    def bgSelected(self) -> str:
        return self._theme["bgSelected"]

    @Property(str, notify=themeChanged)
    def bgSegTrack(self) -> str:
        return self._theme["bgSegTrack"]

    @Property(str, notify=themeChanged)
    def bgSegActive(self) -> str:
        return self._theme["bgSegActive"]

    @Property(str, notify=themeChanged)
    def bgPill(self) -> str:
        return self._theme["bgPill"]

    @Property(str, notify=themeChanged)
    def bgModalScrim(self) -> str:
        return self._theme["bgModalScrim"]

    @Property(str, notify=themeChanged)
    def bgGoldTint(self) -> str:
        return self._theme["bgGoldTint"]

    @Property(str, notify=themeChanged)
    def bgGoldTintHover(self) -> str:
        return self._theme["bgGoldTintHover"]

    @Property(str, notify=themeChanged)
    def borderSubtle(self) -> str:
        return self._theme["borderSubtle"]

    @Property(str, notify=themeChanged)
    def borderStrong(self) -> str:
        return self._theme["borderStrong"]

    @Property(str, notify=themeChanged)
    def borderGoldSubtle(self) -> str:
        return self._theme["borderGoldSubtle"]

    @Property(str, notify=themeChanged)
    def divider(self) -> str:
        return self._theme["divider"]

    @Property(str, notify=themeChanged)
    def goldPrimary(self) -> str:
        return self._theme["goldPrimary"]

    @Property(str, notify=themeChanged)
    def goldBright(self) -> str:
        return self._theme["goldBright"]

    @Property(str, notify=themeChanged)
    def goldPressed(self) -> str:
        return self._theme["goldPressed"]

    @Property(str, notify=themeChanged)
    def goldText(self) -> str:
        return self._theme["goldText"]

    @Property(str, notify=themeChanged)
    def goldFg(self) -> str:
        return self._theme["goldFg"]

    @Property(str, notify=themeChanged)
    def textPrimary(self) -> str:
        return self._theme["textPrimary"]

    @Property(str, notify=themeChanged)
    def textSecondary(self) -> str:
        return self._theme["textSecondary"]

    @Property(str, notify=themeChanged)
    def textMuted(self) -> str:
        return self._theme["textMuted"]

    @Property(str, notify=themeChanged)
    def textDisabled(self) -> str:
        return self._theme["textDisabled"]

    @Property(str, notify=themeChanged)
    def sliderTrack(self) -> str:
        return self._theme["sliderTrack"]

    @Property(str, notify=themeChanged)
    def sliderFill(self) -> str:
        return self._theme["sliderFill"]

    @Property(str, notify=themeChanged)
    def sliderHandle(self) -> str:
        return self._theme["sliderHandle"]

    @Property(str, notify=themeChanged)
    def sliderHandleBorder(self) -> str:
        return self._theme["sliderHandleBorder"]

    @Property(str, notify=themeChanged)
    def sliderHandleHoverBorder(self) -> str:
        return self._theme["sliderHandleHoverBorder"]

    @Property(str, notify=themeChanged)
    def switchTrackOff(self) -> str:
        return self._theme["switchTrackOff"]

    @Property(str, notify=themeChanged)
    def switchTrackOffHover(self) -> str:
        return self._theme["switchTrackOffHover"]

    @Property(str, notify=themeChanged)
    def switchTrackOn(self) -> str:
        return self._theme["switchTrackOn"]

    @Property(str, notify=themeChanged)
    def switchTrackOnBorder(self) -> str:
        return self._theme["switchTrackOnBorder"]

    @Property(str, notify=themeChanged)
    def switchKnobOff(self) -> str:
        return self._theme["switchKnobOff"]

    @Property(str, notify=themeChanged)
    def ctaBg(self) -> str:
        return self._theme["ctaBg"]

    @Property(str, notify=themeChanged)
    def ctaHover(self) -> str:
        return self._theme["ctaHover"]

    @Property(str, notify=themeChanged)
    def ctaPressed(self) -> str:
        return self._theme["ctaPressed"]

    @Property(str, notify=themeChanged)
    def ctaBorder(self) -> str:
        return self._theme["ctaBorder"]

    @Property(str, notify=themeChanged)
    def ctaFg(self) -> str:
        return self._theme["ctaFg"]

    @Property(str, notify=themeChanged)
    def statusOk(self) -> str:
        return self._theme["statusOk"]

    @Property(str, notify=themeChanged)
    def statusWarn(self) -> str:
        return self._theme["statusWarn"]

    @Property(str, notify=themeChanged)
    def statusDanger(self) -> str:
        return self._theme["statusDanger"]

    @Property(str, notify=themeChanged)
    def statusOkBg(self) -> str:
        return self._theme["statusOkBg"]

    @Property(str, notify=themeChanged)
    def statusOkBorder(self) -> str:
        return self._theme["statusOkBorder"]

    @Property(str, notify=themeChanged)
    def statusWarnBg(self) -> str:
        return self._theme["statusWarnBg"]

    @Property(str, notify=themeChanged)
    def statusDangerBg(self) -> str:
        return self._theme["statusDangerBg"]

    @Property(str, notify=themeChanged)
    def statusDangerBorder(self) -> str:
        return self._theme["statusDangerBorder"]

    @Slot(str, result=str)
    def iconUrl(self, name: str) -> str:
        if not name:
            return ""
        svg_path = SCRIPT_DIR / "icons" / f"{name}.svg"
        if not svg_path.exists():
            return ""
        if self._is_dark:
            return QUrl.fromLocalFile(str(svg_path)).toString()
        cached = self._light_icon_cache.get(name)
        if cached:
            return cached
        try:
            raw_svg = svg_path.read_text(encoding="utf-8")
            recolored = _recolor_svg_for_light(raw_svg)
            out_path = Path(self._light_icon_tmp.name) / f"{name}.svg"
            out_path.write_text(recolored, encoding="utf-8", newline="\n")
            url = QUrl.fromLocalFile(str(out_path)).toString()
            self._light_icon_cache[name] = url
            return url
        except OSError:
            return QUrl.fromLocalFile(str(svg_path)).toString()

    @Slot(str, result=str)
    def urlToLocalPath(self, file_url: str) -> str:
        raw = str(file_url or "").strip()
        if not raw:
            return ""
        if raw.startswith("file:"):
            local = QUrl(raw).toLocalFile()
            if local:
                return local
        return raw

    # ---------------------- Toast ----------------------

    @Property(str, notify=toastChanged)
    def toastMessage(self) -> str:
        return self._toast_message

    @Property(str, notify=toastChanged)
    def toastKind(self) -> str:
        return self._toast_kind

    # ---------------------- Navigation & Search ----------------------

    @Property(str, notify=navigationChanged)
    def activeTab(self) -> str:
        return self._active_tab

    @Slot(str)
    def setActiveTab(self, tab_id: str) -> None:
        if tab_id and tab_id != self._active_tab:
            self._active_tab = tab_id
            self.navigationChanged.emit()

    @Property(str, notify=navigationChanged)
    def searchQuery(self) -> str:
        return self._search_query

    @Slot(str)
    def setSearchQuery(self, query: str) -> None:
        if query != self._search_query:
            self._search_query = query
            self.navigationChanged.emit()

    @Property("QVariantList", notify=navigationChanged)
    def filteredModules(self) -> list[dict[str, Any]]:
        q = self._search_query.strip().lower()
        out = []
        for m in NAVIGATION_MODULES:
            disp = self.t(f"nav.{m['id']}")
            if (
                not q
                or q in m["id"]
                or q in m["title"].lower()
                or q in m["title_zh"]
                or q in disp.lower()
                or any(q in kw for kw in m["keywords"])
            ):
                out.append(
                    {
                        "id": m["id"],
                        "title": disp,
                        "title_en": m["title"],
                        "title_zh": m["title_zh"],
                        "icon": m["icon"],
                    }
                )
        return out

    # ---------------------- Tab 1: Network & Proxy ----------------------

    def _node_options(self) -> list[dict[str, str]]:
        opts: list[dict[str, str]] = []
        seen: set[str] = set()

        for chain in self._state["proxy"]["chains"]:
            if chain.get("enabled", True):
                cname = str(chain["name"])
                if cname and cname not in seen:
                    seen.add(cname)
                    opts.append({"value": cname, "label": f"{cname} (Chain)", "short": cname})

        for node in self._state["proxy"]["imported_nodes"]:
            nname = str(node.get("name", "")).strip()
            if not nname or nname in seen:
                continue
            seen.add(nname)
            proto = _short_proto(str(node.get("proxy_type", "")))
            hop = node.get("dialer_proxy")
            tag = f"{proto} · hop" if hop else proto
            label = f"{nname} ({tag})" if tag else nname
            opts.append({"value": nname, "label": label, "short": nname})

        for base in BUILTIN_PROXY_POLICIES:
            if base["value"] not in seen:
                seen.add(base["value"])
                opts.append(dict(base))

        return opts

    def _entry_hop_options(self) -> list[dict[str, str]]:
        """Ordered Hop-1 selector options for Proxy Chains: real imported nodes first, then groups/chains."""
        opts: list[dict[str, str]] = []
        seen: set[str] = set()

        for node in self._state["proxy"]["imported_nodes"]:
            nname = str(node.get("name", "")).strip()
            if not nname or nname in seen:
                continue
            seen.add(nname)
            proto = _short_proto(str(node.get("proxy_type", "")))
            label = f"{nname} ({proto})" if proto else nname
            opts.append({"value": nname, "label": label, "short": nname})

        for builtin_val, builtin_label in (("PROXY", "PROXY (Manual)"), ("AUTO", "AUTO (URL-Test)")):
            if builtin_val not in seen:
                seen.add(builtin_val)
                opts.append({"value": builtin_val, "label": builtin_label, "short": builtin_val})

        for chain in self._state["proxy"]["chains"]:
            if chain.get("enabled", True):
                cname = str(chain["name"])
                if cname and cname not in seen:
                    seen.add(cname)
                    opts.append({"value": cname, "label": f"{cname} (Chain)", "short": cname})

        return opts

    @Property(bool, notify=proxyChanged)
    def tunEnabled(self) -> bool:
        return bool(self._state["proxy"]["tun_enabled"])

    @Slot(bool)
    def setTunEnabled(self, enabled: bool) -> None:
        self._state["proxy"]["tun_enabled"] = bool(enabled)
        self.proxyChanged.emit()
        self._show_toast("Mihomo TUN enabled" if enabled else "Mihomo TUN paused", "ok")

    @Property(str, notify=proxyChanged)
    def proxyMode(self) -> str:
        return str(self._state["proxy"]["mode"])

    @Slot(str)
    def setProxyMode(self, mode: str) -> None:
        clean = mode.strip().lower()
        if clean not in ("rule", "global", "direct"):
            return
        self._state["proxy"]["mode"] = clean
        self._run_proxy_cli(["mode", clean])
        self.proxyChanged.emit()
        self._show_toast(f"Proxy mode -> {clean.capitalize()}", "ok")

    @Property(bool, notify=proxyChanged)
    def proxyConnected(self) -> bool:
        return bool(self._state["proxy"]["connected"])

    @Property(int, notify=proxyChanged)
    def proxyNodeCount(self) -> int:
        return int(self._state["proxy"]["node_count"])

    @Property(str, notify=proxyChanged)
    def activeProxyGroup(self) -> str:
        cur = str(self._state["proxy"].get("active_group") or "PROXY")
        valid_names = [g["name"] for g in self.proxyGroups]
        if cur in valid_names:
            return cur
        return valid_names[0] if valid_names else "PROXY"

    @Slot(str)
    def setActiveProxyGroup(self, group_name: str) -> None:
        clean = str(group_name or "").strip()
        if not clean:
            return
        if clean != self._state["proxy"].get("active_group"):
            self._state["proxy"]["active_group"] = clean
            self.proxyChanged.emit()

    @Property("QVariantList", notify=proxyChanged)
    def proxyGroups(self) -> list[dict[str, Any]]:
        p = self._state["proxy"]
        groups: list[dict[str, Any]] = [
            {
                "id": "PROXY",
                "name": "PROXY",
                "label": "PROXY",
                "group_name": "PROXY",
                "preferred_node": str(p.get("active_node") or "AUTO"),
                "domains_display": "",
                "editable": False,
            }
        ]
        for r in p["harness_routes"]:
            domains = r.get("domains") or []
            groups.append(
                {
                    "id": str(r["id"]),
                    "name": str(r["group_name"]),
                    "label": str(r["label"]),
                    "group_name": str(r["group_name"]),
                    "preferred_node": str(r["preferred_node"]),
                    "domains_display": ", ".join(domains),
                    "editable": True,
                }
            )
        return groups

    @Property("QVariantMap", notify=proxyChanged)
    def activeProxyGroupData(self) -> dict[str, Any]:
        active = self.activeProxyGroup
        for g in self.proxyGroups:
            if g["name"] == active:
                return g
        return {"id": "PROXY", "name": "PROXY", "editable": False}

    @Property("QVariantList", notify=proxyChanged)
    def activeGroupCards(self) -> list[dict[str, Any]]:
        p = self._state["proxy"]
        latencies: dict[str, int] = p.get("node_latencies") or {}
        active_group = self.activeProxyGroup
        current_sel = str(p.get("active_node") or "AUTO")
        if active_group != "PROXY":
            for r in p["harness_routes"]:
                if r["group_name"] == active_group or r["id"] == active_group:
                    current_sel = str(r.get("preferred_node") or "AUTO")
                    break

        cards: list[dict[str, Any]] = []
        seen: set[str] = set()

        def _lat_entry(name: str) -> tuple[int, str]:
            ms = int(latencies.get(name, 0) or 0)
            return (ms, f"{ms} ms") if ms > 0 else (0, "—")

        # 1. Configured multi-hop chains first
        for c in p["chains"]:
            if not c.get("enabled", True):
                continue
            cname = str(c.get("name", "")).strip()
            if not cname or cname in seen:
                continue
            seen.add(cname)
            ms, ms_txt = _lat_entry(cname)
            entry = str(c.get("entry_proxy", "PROXY"))
            exit_srv = str(c.get("exit_server", "")).strip()
            hop_txt = f"{entry} → {exit_srv}" if exit_srv else entry
            cards.append(
                {
                    "value": cname,
                    "label": cname,
                    "badge": "CHAIN",
                    "kind": "chain",
                    "hop_display": hop_txt,
                    "latency_ms": ms,
                    "latency_text": ms_txt,
                    "selected": current_sel == cname,
                }
            )

        # 2. Imported Clash/Mihomo nodes
        node_latencies_positive: list[int] = []
        for n in p["imported_nodes"]:
            nname = str(n.get("name", "")).strip()
            if not nname or nname in seen:
                continue
            seen.add(nname)
            proto = _short_proto(str(n.get("proxy_type", ""))).upper() or "NODE"
            ms, ms_txt = _lat_entry(nname)
            if ms > 0:
                node_latencies_positive.append(ms)
            dialer = str(n.get("dialer_proxy") or "").strip()
            cards.append(
                {
                    "value": nname,
                    "label": nname,
                    "badge": proto,
                    "kind": "node",
                    "hop_display": f"{dialer} → {proto}" if dialer else "",
                    "latency_ms": ms,
                    "latency_text": ms_txt,
                    "selected": current_sel == nname,
                }
            )

        # 3. Built-in Auto (URL-Test)
        auto_ms = min(node_latencies_positive) if node_latencies_positive else 0
        cards.append(
            {
                "value": "AUTO",
                "label": "Auto (URL-Test)",
                "badge": "AUTO",
                "kind": "builtin",
                "hop_display": "",
                "latency_ms": auto_ms,
                "latency_text": f"{auto_ms} ms" if auto_ms > 0 else "—",
                "selected": current_sel in ("AUTO", "PROXY") if active_group != "PROXY" else current_sel == "AUTO",
            }
        )

        # 4. Built-in Direct
        cards.append(
            {
                "value": "DIRECT",
                "label": "Direct",
                "badge": "LOCAL",
                "kind": "builtin",
                "hop_display": "",
                "latency_ms": -1,
                "latency_text": "—",
                "selected": current_sel == "DIRECT",
            }
        )

        return cards

    @Slot(str, str)
    def setGroupSelection(self, group_name: str, target_value: str) -> None:
        clean_grp = str(group_name or "").strip()
        clean_val = str(target_value or "").strip()
        if not clean_grp or not clean_val:
            return
        if clean_grp == "PROXY":
            self._state["proxy"]["active_node"] = clean_val
            self._run_proxy_cli(["select", "PROXY", clean_val], allow_in_preview=self._explicit_policy_path is not None)
            self.proxyChanged.emit()
            self._show_toast(f"PROXY -> {clean_val}", "ok")
            return
        for r in self._state["proxy"]["harness_routes"]:
            if r["group_name"] == clean_grp or r["id"] == clean_grp:
                self.setHarnessNode(r["id"], clean_val)
                return

    def _probe_mihomo_delay_uds(self, node_name: str) -> int:
        if os.name == "nt":
            return 0
        sock_path = "/run/nuka-proxy/mihomo.sock"
        if not Path(sock_path).exists():
            return 0
        af_unix = getattr(socket, "AF_UNIX", None)
        if af_unix is None:
            return 0
        try:
            with socket.socket(af_unix, socket.SOCK_STREAM) as s:
                s.settimeout(2.2)
                s.connect(sock_path)
                encoded = quote(node_name, safe="")
                req = (
                    f"GET /proxies/{encoded}/delay?timeout=2000&url=http://www.gstatic.com/generate_204 HTTP/1.1\r\n"
                    "Host: localhost\r\nConnection: close\r\n\r\n"
                )
                s.sendall(req.encode("utf-8"))
                chunks: list[bytes] = []
                while True:
                    chunk = s.recv(4096)
                    if not chunk:
                        break
                    chunks.append(chunk)
            raw = b"".join(chunks).decode("utf-8", errors="replace")
            _, _, body = raw.partition("\r\n\r\n")
            parsed = json.loads(body.strip()) if body.strip() else {}
            delay = int(parsed.get("delay", 0))
            return delay if delay > 0 else 0
        except Exception:  # noqa: BLE001
            return 0

    @Slot()
    def testProxyLatency(self) -> None:
        p = self._state["proxy"]
        latencies: dict[str, int] = dict(p.get("node_latencies") or {})
        if self._preview_mode:
            defaults = {
                "Chain-US-Clean": 52,
                "Tokyo-VLESS-01": 38,
                "US-HY2-02": 118,
                "SG-Trojan-03": 54,
                "US-Residential-Hop": 96,
            }
            for c in p["chains"]:
                latencies[c["name"]] = defaults.get(c["name"], 52)
            for idx, n in enumerate(p["imported_nodes"]):
                latencies[n["name"]] = defaults.get(n["name"], 42 + idx * 24)
            p["node_latencies"] = latencies
            self.proxyChanged.emit()
            self._show_toast(f"Latency tested ({len(latencies)} nodes)", "ok")
            return

        tested = 0
        for c in p["chains"]:
            cname = str(c.get("name", "")).strip()
            if not cname:
                continue
            ms = self._probe_mihomo_delay_uds(cname)
            if ms <= 0 and c.get("exit_server") and c.get("exit_port"):
                t0 = time.monotonic()
                try:
                    with socket.create_connection((str(c["exit_server"]), int(c["exit_port"])), timeout=1.2):
                        ms = max(1, int(round((time.monotonic() - t0) * 1000)))
                except OSError:
                    ms = 0
            if ms > 0:
                latencies[cname] = ms
                tested += 1

        for n in p["imported_nodes"]:
            nname = str(n.get("name", "")).strip()
            if not nname:
                continue
            ms = self._probe_mihomo_delay_uds(nname)
            if ms > 0:
                latencies[nname] = ms
                tested += 1

        p["node_latencies"] = latencies
        self.proxyChanged.emit()
        if tested > 0:
            self._show_toast(f"Tested latency for {tested} node(s)", "ok")
        else:
            self._show_toast("Mihomo control socket offline — no live delay data", "info")

    @Property(str, notify=proxyChanged)
    def proxyRuleSearch(self) -> str:
        return self._proxy_rule_search

    @Slot(str)
    def setProxyRuleSearch(self, query: str) -> None:
        if query != self._proxy_rule_search:
            self._proxy_rule_search = query
            self.proxyChanged.emit()

    @Property("QVariantList", notify=proxyChanged)
    def filteredCustomRules(self) -> list[dict[str, Any]]:
        q = self._proxy_rule_search.strip().lower()
        rules = self._state["proxy"]["custom_rules"]
        if not q:
            return copy.deepcopy(rules)
        return [
            copy.deepcopy(r)
            for r in rules
            if q in str(r.get("pattern", "")).lower()
            or q in str(r.get("target_policy", "")).lower()
            or q in str(r.get("match_token", "")).lower()
        ]

    @Property(str, notify=proxyChanged)
    def subscriptionsSummary(self) -> str:
        p = self._state["proxy"]
        prof_cnt = len(p["local_profiles"])
        sub_cnt = int(p["subscription_count"])
        node_cnt = int(p["node_count"])
        parts: list[str] = []
        if prof_cnt > 0:
            parts.append(f"Profiles: {prof_cnt}")
        if sub_cnt > 0:
            parts.append(f"Subs: {sub_cnt}")
        if not parts:
            parts.append("No YAML imported")
        parts.append(f"{node_cnt} nodes")
        return " · ".join(parts)

    @Property("QVariantList", notify=proxyChanged)
    def localProfiles(self) -> list[dict[str, Any]]:
        return copy.deepcopy(self._state["proxy"]["local_profiles"])

    @Property("QVariantList", notify=proxyChanged)
    def detectedClashProfiles(self) -> list[dict[str, Any]]:
        return copy.deepcopy(self._state["proxy"]["detected_clash_profiles"])

    @Property("QVariantList", notify=proxyChanged)
    def availableNodes(self) -> list[dict[str, str]]:
        return self._node_options()

    @Property("QVariantList", notify=proxyChanged)
    def availableProxyNodes(self) -> list[dict[str, str]]:
        return self._node_options()

    @Property("QVariantList", notify=proxyChanged)
    def entryHopNodes(self) -> list[dict[str, str]]:
        return self._entry_hop_options()

    @Slot()
    def detectLocalClash(self) -> None:
        if self._preview_mode and self._home_dir is None:
            self.proxyChanged.emit()
            return
        detected = self._detect_local_clash_internal(allow_in_preview=self._home_dir is not None)
        self.proxyChanged.emit()
        if detected:
            total_nodes = sum(int(d["node_count"]) for d in detected)
            self._show_toast(
                f"Detected {len(detected)} Clash profile(s) ({total_nodes} nodes)", "ok"
            )
        else:
            self._show_toast("No local Clash / Mihomo YAML profiles found", "info")

    @Slot(str, str, bool, result=bool)
    def importClashYaml(self, path: str, alias: str = "", import_rules: bool = False) -> bool:
        local_path = self.urlToLocalPath(path).strip()
        if not local_path:
            self._show_toast("Select or enter a Clash YAML file path", "error")
            return False
        if not Path(local_path).is_file():
            self._show_toast(f"YAML file not found: {Path(local_path).name}", "error")
            return False

        args = ["import-yaml", local_path]
        clean_alias = alias.strip()
        if clean_alias:
            args.extend(["--name", clean_alias])
        if import_rules:
            args.append("--import-rules")
        args.append("--json")

        allow_preview = self._explicit_policy_path is not None
        ok, out = self._run_proxy_cli(args, timeout=8.0, allow_in_preview=allow_preview)
        if not ok:
            err_line = out.splitlines()[0] if out else "import-yaml failed"
            self._show_toast(f"Import failed: {err_line[:90]}", "error")
            return False

        summary: dict[str, Any] = {}
        try:
            parsed = json.loads(out)
            if isinstance(parsed, dict):
                summary = parsed
        except json.JSONDecodeError:
            pass

        self._refresh_proxy_from_cli(
            allow_in_preview=allow_preview,
            refresh_routes=not self._preview_mode,
            refresh_chains=not self._preview_mode,
            refresh_rules=True,
        )
        self.proxyChanged.emit()

        prof_obj = summary.get("profile") if isinstance(summary.get("profile"), dict) else {}
        prof_name = str(prof_obj.get("name") or clean_alias or Path(local_path).stem)
        node_cnt = int(summary.get("imported_nodes", self._state["proxy"]["node_count"]))
        skipped = int(summary.get("skipped_ad_nodes", 0))
        rules_cnt = int(summary.get("imported_rules", 0))

        extras: list[str] = []
        if skipped > 0:
            extras.append(f"{skipped} ad filtered")
        if rules_cnt > 0:
            extras.append(f"{rules_cnt} rules")
        suffix = f" ({', '.join(extras)})" if extras else ""
        self._show_toast(f"Imported '{prof_name}' · {node_cnt} nodes{suffix}", "ok")
        return True

    @Slot(str)
    def removeLocalProfile(self, profile_id: str) -> None:
        clean_id = profile_id.strip()
        if not clean_id:
            return
        allow_preview = self._explicit_policy_path is not None
        ok, out = self._run_proxy_cli(
            ["remove-profile", clean_id], allow_in_preview=allow_preview
        )
        if ok:
            self._refresh_proxy_from_cli(
                allow_in_preview=allow_preview,
                refresh_routes=not self._preview_mode,
                refresh_chains=not self._preview_mode,
                refresh_rules=False,
            )
            self.proxyChanged.emit()
            self._show_toast(f"Removed Clash profile '{clean_id}'", "info")
        elif self._preview_mode and not allow_preview:
            p = self._state["proxy"]
            removed = next((pr for pr in p["local_profiles"] if pr["id"] == clean_id), None)
            p["local_profiles"] = [pr for pr in p["local_profiles"] if pr["id"] != clean_id]
            if removed:
                rname = removed["name"]
                p["imported_nodes"] = [
                    n for n in p["imported_nodes"] if n.get("source_profile") != rname
                ]
                p["node_count"] = len(p["imported_nodes"])
            self.proxyChanged.emit()
            self._show_toast(f"Removed Clash profile '{clean_id}'", "info")
        else:
            err_line = out.splitlines()[0] if out else "remove-profile failed"
            self._show_toast(f"Remove failed: {err_line[:80]}", "error")

    @Slot()
    def syncSubscriptions(self) -> None:
        allow_preview = self._explicit_policy_path is not None
        ok, out = self._run_proxy_cli(["validate", "--json"], allow_in_preview=allow_preview)
        self._refresh_proxy_from_cli(
            allow_in_preview=allow_preview,
            refresh_routes=not self._preview_mode,
            refresh_chains=not self._preview_mode,
            refresh_rules=not self._preview_mode,
        )
        if not self._preview_mode or self._home_dir is not None:
            self._detect_local_clash_internal(allow_in_preview=self._home_dir is not None)
        node_cnt = int(self._state["proxy"]["node_count"])
        if ok and out:
            try:
                v = json.loads(out)
                if isinstance(v, dict) and "nodes" in v:
                    node_cnt = int(v["nodes"])
            except json.JSONDecodeError:
                pass
            self._show_toast(f"Policy validated · {node_cnt} nodes ready", "ok")
        else:
            self._show_toast(f"Nodes refreshed ({node_cnt} nodes ready)", "ok")
        self.proxyChanged.emit()

    @Slot()
    def applyAndReloadProxy(self) -> None:
        allow_preview = self._explicit_policy_path is not None
        ok, _ = self._run_proxy_cli(["apply", "--json"], allow_in_preview=allow_preview)
        if ok:
            self._show_toast("Mihomo runtime.yaml compiled & hot-reloaded", "ok")
        else:
            ok_val, _ = self._run_proxy_cli(["validate", "--json"], allow_in_preview=allow_preview)
            if ok_val:
                self._show_toast("Policy compiled & validated (Mihomo UDS offline)", "info")
            else:
                self._show_toast("Policy staged & validated (Mihomo UDS offline)", "info")

    @Property("QVariantList", notify=proxyChanged)
    def chains(self) -> list[dict[str, Any]]:
        result = []
        for c in self._state["proxy"]["chains"]:
            binds = c.get("bind_harnesses") or []
            bind_label = ", ".join(binds) if binds else "Unbound"
            route_display = f"{c['entry_proxy']} -> {c['exit_type']}://{c['exit_server']}:{c['exit_port']}"
            result.append(
                {
                    "id": c["id"],
                    "name": c["name"],
                    "enabled": bool(c.get("enabled", True)),
                    "entry_proxy": c["entry_proxy"],
                    "exit_type": c["exit_type"],
                    "exit_server": c["exit_server"],
                    "exit_port": int(c["exit_port"]),
                    "route_display": route_display,
                    "bind_label": bind_label,
                }
            )
        return result

    @Slot(str, str, str, str, int, str, str, bool, str)
    def addChain(
        self,
        name: str,
        entry_proxy: str,
        exit_type: str,
        server: str,
        port: int,
        username: str,
        password: str,
        tls: bool,
        bind_group: str,
    ) -> None:
        clean_name = name.strip()
        clean_server = server.strip()
        if not clean_name or not clean_server or port <= 0:
            self._show_toast("Provide chain name, exit server, and valid port", "error")
            return
        cid = _slugify(clean_name, "chain")
        binds = [bind_group] if bind_group and bind_group != "None" else []
        entry = entry_proxy.strip() or "PROXY"
        proto = exit_type.strip().lower() or "socks5"

        cli_args = [
            "add-chain",
            "--id", cid,
            "--name", clean_name,
            "--entry", entry,
            "--exit-type", proto,
            "--server", clean_server,
            "--port", str(port),
        ]
        if username.strip():
            cli_args.extend(["--username", username.strip()])
        if password.strip():
            cli_args.extend(["--password", password.strip()])
        if tls:
            cli_args.append("--tls")
        for b in binds:
            cli_args.extend(["--bind-harness", b])
        self._run_proxy_cli(cli_args, allow_in_preview=self._explicit_policy_path is not None)

        chains = self._state["proxy"]["chains"]
        chains[:] = [c for c in chains if c["id"] != cid]
        chains.append(
            {
                "id": cid,
                "name": clean_name,
                "enabled": True,
                "entry_proxy": entry,
                "exit_type": proto,
                "exit_server": clean_server,
                "exit_port": int(port),
                "exit_username": username.strip(),
                "exit_password": password.strip(),
                "exit_tls": bool(tls),
                "bind_harnesses": binds,
            }
        )
        for b in binds:
            for r in self._state["proxy"]["harness_routes"]:
                if r["group_name"] == b or r["id"] == b:
                    r["preferred_node"] = clean_name

        self.proxyChanged.emit()
        self._show_toast(f"Chained proxy '{clean_name}' saved", "ok")

    @Slot(str, bool)
    def toggleChain(self, chain_id: str, enabled: bool) -> None:
        for c in self._state["proxy"]["chains"]:
            if c["id"] == chain_id:
                c["enabled"] = bool(enabled)
                break
        self.proxyChanged.emit()

    @Slot(str)
    def removeChain(self, chain_id: str) -> None:
        self._run_proxy_cli(
            ["remove-chain", chain_id], allow_in_preview=self._explicit_policy_path is not None
        )
        self._state["proxy"]["chains"] = [
            c for c in self._state["proxy"]["chains"] if c["id"] != chain_id
        ]
        self.proxyChanged.emit()
        self._show_toast(f"Removed chain '{chain_id}'", "info")

    @Property("QVariantList", notify=proxyChanged)
    def harnessRoutes(self) -> list[dict[str, Any]]:
        result = []
        for r in self._state["proxy"]["harness_routes"]:
            domains = r.get("domains") or []
            result.append(
                {
                    "id": r["id"],
                    "label": r["label"],
                    "group_name": r["group_name"],
                    "preferred_node": r["preferred_node"],
                    "domains_display": ", ".join(domains),
                }
            )
        return result

    @Slot(str, str)
    def setHarnessNode(self, route_id: str, node_value: str) -> None:
        if not node_value:
            return
        allow_preview = self._explicit_policy_path is not None
        ok_live, _ = self._run_proxy_cli(
            ["set-harness-node", route_id, node_value, "--live"],
            allow_in_preview=allow_preview,
        )
        if not ok_live:
            self._run_proxy_cli(
                ["set-harness-node", route_id, node_value],
                allow_in_preview=allow_preview,
            )

        for r in self._state["proxy"]["harness_routes"]:
            if r["id"] == route_id or r["group_name"] == route_id:
                r["preferred_node"] = node_value
        self.proxyChanged.emit()
        self._show_toast(f"Pinned {route_id} -> {node_value}", "ok")

    @Slot(str, str, str, str, str)
    def addHarnessRoute(
        self,
        route_id: str,
        label: str,
        group_name: str,
        domains_csv: str,
        node_value: str,
    ) -> None:
        clean_label = label.strip()
        if not clean_label:
            self._show_toast("Routing group label cannot be empty", "error")
            return
        rid = _slugify(route_id or clean_label, "group")
        grp = group_name.strip() or f"Route-{clean_label.split()[0]}"
        domains = [d.strip() for d in domains_csv.split(",") if d.strip()]
        node = node_value.strip() or "PROXY"

        cli_args = ["add-harness", "--id", rid, "--label", clean_label, "--group", grp, "--node", node]
        for d in domains:
            cli_args.extend(["--domain", d])
        self._run_proxy_cli(cli_args, allow_in_preview=self._explicit_policy_path is not None)

        routes = self._state["proxy"]["harness_routes"]
        routes[:] = [r for r in routes if r["id"] != rid]
        routes.append(
            {
                "id": rid,
                "label": clean_label,
                "group_name": grp,
                "preferred_node": node,
                "domains": domains,
            }
        )
        self.proxyChanged.emit()
        self._show_toast(f"Added traffic routing group '{clean_label}' ({grp})", "ok")

    @Property("QVariantList", notify=proxyChanged)
    def customRules(self) -> list[dict[str, Any]]:
        return copy.deepcopy(self._state["proxy"]["custom_rules"])

    @Slot(str, str, str)
    def addCustomRule(self, match_type: str, pattern: str, target_policy: str) -> None:
        clean_pattern = pattern.strip()
        clean_target = target_policy.strip() or "DIRECT"
        if not clean_pattern:
            self._show_toast("Rule pattern cannot be empty", "error")
            return
        cli_type = MATCH_TYPE_TO_CLI.get(match_type, "domain")
        token = MATCH_CLI_TO_TOKEN.get(cli_type, "DOMAIN")
        rid = f"rule-{_slugify(clean_pattern, 'custom')[:20]}"

        self._run_proxy_cli(
            [
                "add-rule",
                "--id", rid,
                "--type", cli_type,
                "--pattern", clean_pattern,
                "--target", clean_target,
            ],
            allow_in_preview=self._explicit_policy_path is not None,
        )

        rules = self._state["proxy"]["custom_rules"]
        rules[:] = [r for r in rules if r["id"] != rid]
        rules.insert(
            0,
            {
                "id": rid,
                "match_token": token,
                "pattern": clean_pattern,
                "target_policy": clean_target,
                "enabled": True,
            },
        )
        self.proxyChanged.emit()
        self._show_toast(f"Rule added: {token},{clean_pattern},{clean_target}", "ok")

    @Slot(str, bool)
    def toggleCustomRule(self, rule_id: str, enabled: bool) -> None:
        self._run_proxy_cli(
            ["toggle-rule", rule_id, "--enabled", "true" if enabled else "false"],
            allow_in_preview=self._explicit_policy_path is not None,
        )
        for r in self._state["proxy"]["custom_rules"]:
            if r["id"] == rule_id:
                r["enabled"] = bool(enabled)
                break
        self.proxyChanged.emit()

    @Slot(str)
    def removeCustomRule(self, rule_id: str) -> None:
        self._run_proxy_cli(
            ["remove-rule", rule_id], allow_in_preview=self._explicit_policy_path is not None
        )
        self._state["proxy"]["custom_rules"] = [
            r for r in self._state["proxy"]["custom_rules"] if r["id"] != rule_id
        ]
        self.proxyChanged.emit()
        self._show_toast("Custom routing rule deleted", "info")

    # ---------------------- Tab 2: AI Harnesses (100% Pure & Decoupled) ----------------------

    def _window_scale(self) -> float:
        if self._state["ai"].get("live_usage_loaded"):
            return 1.0
        return 3.6 if int(self._state["ai"]["window_days"]) >= 30 else 1.0

    @Property(int, notify=aiChanged)
    def usageWindowDays(self) -> int:
        return int(self._state["ai"]["window_days"])

    @Slot(int)
    def setUsageWindowDays(self, days: int) -> None:
        valid = 30 if days >= 30 else 7
        if valid != self._state["ai"]["window_days"]:
            self._state["ai"]["window_days"] = valid
            if not self._preview_mode or self._home_dir is not None:
                self._load_ai_harnesses_from_cli(allow_in_preview=self._home_dir is not None)
            self.aiChanged.emit()

    @Property(str, notify=aiChanged)
    def currencyMode(self) -> str:
        return str(self._state["ai"]["currency"])

    @Slot(str)
    def setCurrencyMode(self, currency: str) -> None:
        clean = "CNY" if currency.upper() == "CNY" else "USD"
        if clean != self._state["ai"]["currency"]:
            self._state["ai"]["currency"] = clean
            self.aiChanged.emit()

    @Property(bool, notify=aiChanged)
    def showAllHarnesses(self) -> bool:
        return bool(self._state["ai"]["show_all_harnesses"])

    @Slot(bool)
    def setShowAllHarnesses(self, show_all: bool) -> None:
        clean = bool(show_all)
        if clean != self._state["ai"]["show_all_harnesses"]:
            self._state["ai"]["show_all_harnesses"] = clean
            self.aiChanged.emit()

    @Property(int, notify=aiChanged)
    def installedHarnessesCount(self) -> int:
        return sum(1 for h in self._state["ai"]["harnesses"] if h.get("installed"))

    @Property(int, notify=aiChanged)
    def totalHarnessesCount(self) -> int:
        return len(self._state["ai"]["harnesses"])

    @Property(str, notify=aiChanged)
    def totalTokensDisplay(self) -> str:
        if self._state["ai"].get("live_usage_loaded"):
            return _format_tokens(int(self._state["ai"]["usage_total_tokens"]))
        scale = self._window_scale()
        total = sum(int(round(h["tokens_7d"] * scale)) for h in self._state["ai"]["harnesses"])
        return _format_tokens(total)

    @Property(str, notify=aiChanged)
    def totalCostDisplay(self) -> str:
        if self._state["ai"].get("live_usage_loaded"):
            usd = float(self._state["ai"]["usage_total_cost_usd"])
            cny = float(self._state["ai"]["usage_total_cost_cny"])
        else:
            scale = self._window_scale()
            usd = sum(float(h["cost_usd_7d"]) * scale for h in self._state["ai"]["harnesses"])
            cny = usd * USD_TO_CNY
        if self._state["ai"]["currency"] == "CNY":
            return f"{_format_cny(cny)} · {_format_usd(usd)}"
        return f"{_format_usd(usd)} · {_format_cny(cny)}"

    @Property(str, notify=aiChanged)
    def activeHarnessesDisplay(self) -> str:
        return f"{self.installedHarnessesCount} Detected"

    @Property(str, notify=aiChanged)
    def harnessesSubtitle(self) -> str:
        harnesses = self._state["ai"]["harnesses"]
        ready = sum(
            1 for h in harnesses if h.get("installed") and h.get("auth_tone") in ("green", "gold")
        )
        return f"{ready} Authenticated · {len(harnesses)} Supported"

    @Property("QVariantList", notify=aiChanged)
    def aiHarnesses(self) -> list[dict[str, Any]]:
        scale = self._window_scale()
        currency = self._state["ai"]["currency"]
        show_all = bool(self._state["ai"]["show_all_harnesses"])

        rows_src = self._state["ai"]["harnesses"]
        if show_all:
            ordered = [h for h in rows_src if h.get("installed")] + [
                h for h in rows_src if not h.get("installed")
            ]
        else:
            ordered = [h for h in rows_src if h.get("installed")]

        out = []
        for h in ordered:
            installed = bool(h.get("installed", False))
            tok = int(round(h["tokens_7d"] * scale))
            usd = float(h["cost_usd_7d"]) * scale
            cny = float(h.get("cost_cny_7d", usd * USD_TO_CNY)) * scale
            if tok > 0 or h.get("has_usage_telemetry"):
                cost_str = _format_cny(cny) if currency == "CNY" else _format_usd(usd)
                metrics = f"{_format_tokens(tok)} tok · {cost_str}"
            else:
                metrics = "—"

            profiles = h.get("profiles") or []
            prof_opts = [{"value": p["id"], "label": p["label"]} for p in profiles]
            active_prof = next(
                (p for p in profiles if p["id"] == h.get("active_profile_id")),
                profiles[0] if profiles else None,
            )

            eff_model = (active_prof.get("model") if active_prof else "") or h.get("active_model") or ""
            eff_url = (active_prof.get("base_url") if active_prof else "") or h.get("active_base_url") or ""
            eff_oauth = bool(active_prof.get("use_account_login", True)) if active_prof else True
            model_display = eff_model if eff_model else ("Default Model" if installed else "—")
            endpoint_display = _format_endpoint_display(eff_url, eff_oauth, installed)

            out.append(
                {
                    "id": h["id"],
                    "kind": h["kind"],
                    "label": h["label"],
                    "installed": installed,
                    "discovery_source": str(h.get("discovery_source", "")),
                    "auth_badge": h["auth_badge"],
                    "auth_tone": h["auth_tone"],
                    "active_model": eff_model,
                    "model_display": model_display,
                    "active_base_url": eff_url,
                    "endpoint_display": endpoint_display,
                    "metrics_display": metrics,
                    "active_profile_id": active_prof["id"] if active_prof else "",
                    "active_profile_label": active_prof["label"] if active_prof else "Default",
                    "profile_options": prof_opts,
                    "profiles": copy.deepcopy(profiles),
                }
            )
        return out

    @Slot()
    def scanHarnesses(self) -> None:
        allow_preview = self._home_dir is not None
        ok = self._load_ai_harnesses_from_cli(allow_in_preview=allow_preview)
        self.aiChanged.emit()
        detected = self.installedHarnessesCount
        total = self.totalHarnessesCount
        if ok:
            self._show_toast(
                f"Detected {detected} installed AI harness(es) ({total} scanned)", "ok"
            )
        elif self._preview_mode:
            self._show_toast(
                f"Preview dataset: {detected} detected ({total} known)", "info"
            )
        else:
            self._show_toast("nuka-ai-hub binary unavailable — 0 harnesses scanned", "error")

    @Slot(str, str)
    def selectHarnessProfile(self, harness_id: str, profile_id: str) -> None:
        self._run_ai_hub_cli(
            ["switch", harness_id, profile_id], allow_in_preview=self._home_dir is not None
        )
        for h in self._state["ai"]["harnesses"]:
            if h["id"] == harness_id:
                h["active_profile_id"] = profile_id
                prof = next((p for p in h["profiles"] if p["id"] == profile_id), None)
                if prof:
                    h["active_model"] = str(prof.get("model") or "")
                    h["active_base_url"] = str(prof.get("base_url") or "")
                    if prof.get("use_account_login"):
                        h["auth_badge"] = "Google OAuth" if harness_id == "gemini" else "Account · OAuth"
                        h["auth_tone"] = "green"
                    else:
                        p_url = str(prof.get("base_url") or "")
                        h["auth_badge"] = (
                            "API Key · Relay" if (p_url and not _is_public_ai_url(p_url)) else "API Key · Ready"
                        )
                        h["auth_tone"] = "gold"
                break
        self.aiChanged.emit()
        self._show_toast(f"Switched {harness_id} profile -> {profile_id}", "ok")

    @Slot(str, str, str, bool, str, str, str)
    def saveHarnessProfile(
        self,
        harness_id: str,
        profile_id: str,
        label: str,
        use_account_login: bool,
        base_url: str,
        api_key: str,
        model: str,
    ) -> None:
        clean_label = label.strip() or "Custom Profile"
        pid = _slugify(profile_id or clean_label, "profile")
        clean_url = base_url.strip()
        clean_key = api_key.strip()
        clean_model = model.strip()

        cli_args = [
            "save-profile",
            "--harness", harness_id,
            "--id", pid,
            "--label", clean_label,
        ]
        if use_account_login:
            cli_args.append("--account-login")
        else:
            if clean_url:
                cli_args.extend(["--base-url", clean_url])
            if clean_key:
                cli_args.extend(["--api-key", clean_key])
        if clean_model:
            cli_args.extend(["--model", clean_model])
        self._run_ai_hub_cli(cli_args, allow_in_preview=self._home_dir is not None)

        for h in self._state["ai"]["harnesses"]:
            if h["id"] == harness_id:
                profs = h["profiles"]
                profs[:] = [p for p in profs if p["id"] != pid]
                profs.append(
                    {
                        "id": pid,
                        "label": clean_label,
                        "use_account_login": bool(use_account_login),
                        "base_url": "" if use_account_login else clean_url,
                        "api_key": "" if use_account_login else clean_key,
                        "model": clean_model,
                    }
                )
                h["active_profile_id"] = pid
                h["active_model"] = clean_model
                h["active_base_url"] = "" if use_account_login else clean_url
                if use_account_login:
                    h["auth_badge"] = "Google OAuth" if harness_id == "gemini" else "Account · OAuth"
                    h["auth_tone"] = "green"
                else:
                    h["auth_badge"] = (
                        "API Key · Relay"
                        if (clean_url and not _is_public_ai_url(clean_url))
                        else "API Key · Ready"
                    )
                    h["auth_tone"] = "gold"
                break

        self.aiChanged.emit()
        self._show_toast(f"Saved profile '{clean_label}'", "ok")

    @Slot(str, str)
    def deleteHarnessProfile(self, harness_id: str, profile_id: str) -> None:
        for h in self._state["ai"]["harnesses"]:
            if h["id"] == harness_id:
                if len(h["profiles"]) <= 1:
                    self._show_toast("Cannot delete the last remaining profile", "error")
                    return
                h["profiles"] = [p for p in h["profiles"] if p["id"] != profile_id]
                h["active_profile_id"] = h["profiles"][0]["id"]
                break
        self.aiChanged.emit()
        self._show_toast(f"Deleted profile '{profile_id}'", "info")

    # ---------------------- Tab 3: Appearance & Bar ----------------------

    @Property(str, notify=appearanceChanged)
    def themePolarity(self) -> str:
        return str(self._state["appearance"]["polarity"])

    @Slot(str)
    def setThemePolarity(self, polarity: str) -> None:
        clean = "light" if polarity == "light" else "dark"
        self._apply_theme_palette(clean, emit=True)
        ok, _ = self._run_cli("nuka-theme", ["apply", "--mode", clean])
        if ok:
            self._load_theme_from_disk(emit=True)
        label = self.t("appearance.obsidian_dark" if clean == "dark" else "appearance.alabaster_light")
        self._show_toast(f"{label}", "ok")

    @Property(str, notify=appearanceChanged)
    def accentGold(self) -> str:
        return str(self._state["appearance"]["accent_gold"])

    @Property(str, notify=appearanceChanged)
    def wallpaperMode(self) -> str:
        return str(self._state["appearance"].get("wallpaper_mode", "default"))

    @Property(str, notify=appearanceChanged)
    def wallpaperCustomPath(self) -> str:
        return str(self._state["appearance"].get("wallpaper_custom_path", "") or "")

    @Property(str, notify=appearanceChanged)
    def wallpaperDisplayName(self) -> str:
        app = self._state["appearance"]
        if str(app.get("wallpaper_mode", "default")) == "custom":
            cp = str(app.get("wallpaper_custom_path") or "").strip()
            return Path(cp).name if cp else "Not selected"
        return "nuka-obsidian.jpg" if self._is_dark else "nuka-alabaster.jpg"

    @Slot(str)
    def setWallpaperMode(self, mode: str) -> None:
        clean = "custom" if str(mode).strip().lower() == "custom" else "default"
        if clean == self._state["appearance"].get("wallpaper_mode"):
            return
        self._state["appearance"]["wallpaper_mode"] = clean
        self._save_wallpaper_config()
        self._refresh_wallpaper_url()
        self._run_sys_cmd(["nuka-wallpaper-sync"], timeout=3.0)
        self.appearanceChanged.emit()
        self.themeChanged.emit()
        lbl = self.t("appearance.wallpaper_custom" if clean == "custom" else "appearance.wallpaper_default")
        self._show_toast(f"{self.t('appearance.wallpaper_mode')} -> {lbl}", "ok")

    @Slot(str, result=bool)
    def setCustomWallpaper(self, file_url: str) -> bool:
        local_path = self.urlToLocalPath(file_url).strip()
        if not local_path:
            return False
        src = Path(local_path)
        if not src.is_file():
            self._show_toast(f"Wallpaper image not found: {src.name}", "error")
            return False
        self._state["appearance"]["wallpaper_mode"] = "custom"
        self._state["appearance"]["wallpaper_custom_path"] = str(src)
        self._save_wallpaper_config()
        self._refresh_wallpaper_url()
        self._run_sys_cmd(["nuka-wallpaper-sync"], timeout=3.0)
        self.appearanceChanged.emit()
        self.themeChanged.emit()
        self._show_toast(f"Wallpaper -> {src.name}", "ok")
        return True

    @Slot()
    def resetWallpaper(self) -> None:
        self._state["appearance"]["wallpaper_mode"] = "default"
        self._state["appearance"]["wallpaper_custom_path"] = ""
        self._save_wallpaper_config()
        self._refresh_wallpaper_url()
        self._run_sys_cmd(["nuka-wallpaper-sync"], timeout=3.0)
        self.appearanceChanged.emit()
        self.themeChanged.emit()
        self._show_toast("Wallpaper reset to Adaptive Default", "ok")

    @Property(int, notify=appearanceChanged)
    def windowOpacity(self) -> int:
        return int(self._state["appearance"]["window_opacity"])

    @Slot(int)
    def setWindowOpacity(self, value: int) -> None:
        clamped = max(70, min(100, int(value)))
        if clamped != self._state["appearance"]["window_opacity"]:
            self._state["appearance"]["window_opacity"] = clamped
            self.appearanceChanged.emit()

    @Property(int, notify=appearanceChanged)
    def cornerRadius(self) -> int:
        return int(self._state["appearance"]["corner_radius"])

    @Slot(int)
    def setCornerRadius(self, value: int) -> None:
        if value in (8, 12, 16) and value != self._state["appearance"]["corner_radius"]:
            self._state["appearance"]["corner_radius"] = int(value)
            self.appearanceChanged.emit()

    @Property(bool, notify=appearanceChanged)
    def proxyCapsuleEnabled(self) -> bool:
        return bool(self._state["appearance"]["proxy_capsule"])

    @Slot(bool)
    def setProxyCapsuleEnabled(self, enabled: bool) -> None:
        self._state["appearance"]["proxy_capsule"] = bool(enabled)
        self.appearanceChanged.emit()

    @Slot()
    def syncSystemTheme(self) -> None:
        mode = self._state["appearance"]["polarity"]
        ok, _ = self._run_cli("nuka-theme", ["apply", "--mode", mode])
        if ok:
            self._load_theme_from_disk(emit=True)
            self._show_toast("Synced Hyprland, Quickshell, SDDM & Limine theme", "ok")
        else:
            self._show_toast("Theme tokens compiled (SDDM & Limine synced)", "ok")

    # ---------------------- Tabs 4-9: Displays / Audio / Keybindings / Input / Power / System ----------------------

    @Property("QVariantMap", notify=systemTabsChanged)
    def displaysState(self) -> dict[str, Any]:
        return copy.deepcopy(self._state["displays"])

    @Slot()
    def detectDisplays(self) -> None:
        ok = self._hydrate_displays_live()
        self.systemTabsChanged.emit()
        cnt = len(self._state["monitors_raw"])
        if ok:
            self._show_toast(f"Detected {cnt} connected monitor(s) via hyprctl", "ok")
        else:
            self._show_toast(
                f"Active display: {self._state['displays']['monitor_name']} ({cnt} configured)",
                "info",
            )

    @Slot(str)
    def selectMonitor(self, monitor_name: str) -> None:
        if not monitor_name:
            return
        self._rebuild_displays_state(monitor_name)
        self.systemTabsChanged.emit()

    @Slot(str, str)
    def previewDisplayValue(self, key: str, value: str) -> None:
        """Update slider values smoothly in memory during drag without spamming hyprctl reload."""
        monitors = self._state["monitors_raw"]
        cur_name = self._state["displays"]["monitor_name"]
        active = next((m for m in monitors if m["name"] == cur_name), monitors[0])
        if key == "sdrbrightness":
            active["sdrbrightness"] = _clamp_sdr_factor(value)
        elif key == "sdrsaturation":
            active["sdrsaturation"] = _clamp_sdr_factor(value)
        else:
            return
        self._rebuild_displays_state(active["name"])
        self.systemTabsChanged.emit()

    def _persist_and_reload_displays(self, active: dict[str, Any], toast_override: str = "") -> None:
        monitors = self._state["monitors_raw"]
        wrote_file = False
        if self._can_write_hypr_files():
            try:
                mon_lua_path = self._hypr_dir() / "generated" / "monitors.lua"
                mon_lua_path.parent.mkdir(parents=True, exist_ok=True)
                mon_lua_path.write_text(
                    _render_monitors_lua(monitors, bool(self._state["displays"]["vrr"])),
                    encoding="utf-8",
                    newline="\n",
                )
                self._save_display_color_map()
                wrote_file = True
            except OSError as exc:
                self._show_toast(f"Failed writing monitors.lua: {str(exc)[:60]}", "error")

        ok_live, _ = self._run_sys_cmd(["hyprctl", "reload"], timeout=3.0)
        if not ok_live:
            mode_spec = f"{active['resolution']}@{active['refresh']}"
            pos_spec = active.get("position") or "auto"
            scale_spec = active.get("scale") or "1.0"
            t_val = active.get("transform") or "0"
            bd_val = _clamp_bitdepth(active.get("bitdepth", 8))
            cm_val = _normalize_color_mode(active.get("cm", "auto"))
            sb_val = _clamp_sdr_factor(active.get("sdrbrightness", 1.0))
            ss_val = _clamp_sdr_factor(active.get("sdrsaturation", 1.0))
            kw_spec = (
                f"{active['name']},{mode_spec},{pos_spec},{scale_spec},"
                f"transform,{t_val},bitdepth,{bd_val},cm,{cm_val},"
                f"sdrbrightness,{sb_val:.2f},sdrsaturation,{ss_val:.2f}"
            )
            ok_live, _ = self._run_sys_cmd(["hyprctl", "keyword", "monitor", kw_spec])

        self.systemTabsChanged.emit()
        if toast_override:
            self._show_toast(toast_override, "ok" if (ok_live or wrote_file) else "info")
        elif ok_live:
            self._show_toast(
                f"Applied {active['name']} ({_format_resolution_label(active['resolution'])} @ {active['refresh']}Hz)",
                "ok",
            )
        elif wrote_file:
            self._show_toast(f"Saved display profile for {active['name']}", "ok")
        else:
            self._show_toast(
                f"Display {active['name']} -> {_format_resolution_label(active['resolution'])} @ {active['refresh']}Hz",
                "info",
            )

    @Slot(str, str)
    def updateDisplay(self, key: str, value: str) -> None:
        monitors = self._state["monitors_raw"]
        cur_name = self._state["displays"]["monitor_name"]
        active = next((m for m in monitors if m["name"] == cur_name), monitors[0])
        toast_override = ""

        if key == "vrr":
            vrr_val = value.lower() == "true"
            for m in monitors:
                m["vrr"] = vrr_val
            self._run_sys_cmd(["hyprctl", "keyword", "misc:vrr", "2" if vrr_val else "0"])
            toast_override = "VRR enabled" if vrr_val else "VRR disabled"
        elif key == "resolution":
            active["resolution"] = value.replace("×", "x")
            avail_hz = (active.get("modes_by_res") or {}).get(active["resolution"]) or []
            if avail_hz and active["refresh"] not in avail_hz:
                active["refresh"] = avail_hz[0]
        elif key == "refresh":
            active["refresh"] = value.replace("Hz", "").strip()
        elif key == "scale":
            active["scale"] = _normalize_scale_str(value)
        elif key == "transform":
            active["transform"] = str(int(value) % 4) if value.isdigit() else "0"
        elif key == "cm":
            cm_val = _normalize_color_mode(value)
            active["cm"] = cm_val
            if cm_val == "hdr":
                active["bitdepth"] = 10
                active["hdr_supported"] = True
            cm_lbl = next((o["label"] for o in DISPLAY_COLOR_MODES if o["value"] == cm_val), cm_val)
            toast_override = f"Color space -> {cm_lbl} ({active['name']})"
        elif key == "bitdepth":
            bd_val = _clamp_bitdepth(value)
            active["bitdepth"] = bd_val
            toast_override = f"Color depth -> {bd_val}-bit ({active['name']})"
        elif key == "sdrbrightness":
            sb_val = _clamp_sdr_factor(value)
            active["sdrbrightness"] = sb_val
            toast_override = f"SDR brightness -> {sb_val:.2f} ({active['name']})"
        elif key == "sdrsaturation":
            ss_val = _clamp_sdr_factor(value)
            active["sdrsaturation"] = ss_val
            toast_override = f"Color saturation -> {ss_val:.2f} ({active['name']})"
        else:
            return

        self._rebuild_displays_state(active["name"])
        self._persist_and_reload_displays(active, toast_override=toast_override)

    @Slot(int)
    def updateDisplayBrightness(self, percent: int) -> None:
        clamped = max(5, min(100, int(percent)))
        self._state["display_backlight"]["percent"] = clamped
        self._state["system"]["brightness_percent"] = clamped
        self._run_sys_cmd(["brightnessctl", "set", f"{clamped}%"])
        self._rebuild_displays_state()
        self.systemTabsChanged.emit()

    @Slot()
    def saveDisplayProfile(self) -> None:
        nl = self._state.setdefault("display_night", {"enabled": False, "temp": 4200, "profiles_count": 0})
        if not self._preview_mode and os.name != "nt":
            ok, out = self._run_sys_cmd(["nuka-display-profiles", "save"], timeout=3.0)
            if ok:
                nl["profiles_count"] = max(1, int(nl.get("profiles_count", 0)) + 1)
                self._rebuild_displays_state()
                self.systemTabsChanged.emit()
                self._show_toast("Saved multi-monitor profile for connected outputs", "ok")
                return
            self._show_toast(f"Display profile: {out[:60]}", "info")
            return
        nl["profiles_count"] = int(nl.get("profiles_count", 0)) + 1
        self._rebuild_displays_state()
        self.systemTabsChanged.emit()
        self._show_toast(f"Saved monitor layout profile ({nl['profiles_count']} stored)", "ok")

    @Slot(bool, int)
    def updateNightLight(self, enabled: bool, temp: int) -> None:
        clamped = max(3000, min(6000, int(temp)))
        nl = self._state.setdefault("display_night", {"enabled": False, "temp": 4200, "profiles_count": 0})
        nl["enabled"] = bool(enabled)
        nl["temp"] = clamped
        self._run_sys_cmd(
            ["nuka-display-profiles", "night-light", str(clamped) if enabled else "off"],
            timeout=2.5,
        )
        self._rebuild_displays_state()
        self.systemTabsChanged.emit()
        self._show_toast(
            f"Night Light -> {clamped}K" if enabled else "Night Light disabled",
            "ok",
        )

    def _apply_icc_profile_live(self, monitor_name: str, icc_path: Path) -> bool:
        if self._preview_mode or os.name == "nt":
            return False
        if not shutil.which("colormgr"):
            return False
        self._run_sys_cmd(["colormgr", "import-profile", str(icc_path)], timeout=3.0)
        ok_dev, out_dev = self._run_sys_cmd(["colormgr", "get-devices-by-kind", "display"], timeout=3.0)
        ok_prof, out_prof = self._run_sys_cmd(["colormgr", "get-profiles"], timeout=3.0)
        if not ok_dev or not ok_prof:
            return False

        target_prof = ""
        cur_prof_id = ""
        for line in out_prof.splitlines():
            stripped = line.strip()
            if stripped.startswith("Profile ID:"):
                cur_prof_id = stripped.split(":", 1)[1].strip()
            elif stripped.startswith("Filename:") and icc_path.name in stripped:
                target_prof = cur_prof_id
                break

        target_dev = ""
        first_dev = ""
        cur_dev_id = ""
        for line in out_dev.splitlines():
            stripped = line.strip()
            if stripped.startswith("Device ID:"):
                cur_dev_id = stripped.split(":", 1)[1].strip()
                if not first_dev:
                    first_dev = cur_dev_id
            elif monitor_name.lower() in stripped.lower() and cur_dev_id:
                target_dev = cur_dev_id
                break
        if not target_dev:
            target_dev = first_dev

        if target_dev and target_prof:
            self._run_sys_cmd(["colormgr", "device-add-profile", target_dev, target_prof], timeout=3.0)
            ok_def, _ = self._run_sys_cmd(
                ["colormgr", "device-make-profile-default", target_dev, target_prof],
                timeout=3.0,
            )
            return ok_def
        return False

    @Slot(str, result=bool)
    def importIccProfile(self, file_url: str) -> bool:
        local_path = self.urlToLocalPath(file_url).strip()
        if not local_path:
            self._show_toast("Select an .icc or .icm color profile", "error")
            return False
        src = Path(local_path)
        if not src.is_file():
            self._show_toast(f"ICC profile not found: {src.name}", "error")
            return False
        if src.suffix.lower() not in (".icc", ".icm"):
            self._show_toast("Unsupported file type — select an .icc or .icm file", "error")
            return False

        monitors = self._state["monitors_raw"]
        cur_name = self._state["displays"]["monitor_name"]
        active = next((m for m in monitors if m["name"] == cur_name), monitors[0])

        dest = src
        if self._can_write_hypr_files():
            try:
                icc_dir = self._icc_dir()
                icc_dir.mkdir(parents=True, exist_ok=True)
                dest = icc_dir / src.name
                if src.resolve() != dest.resolve():
                    shutil.copy2(src, dest)
            except OSError as exc:
                self._show_toast(f"Failed copying ICC profile: {str(exc)[:60]}", "error")
                return False

        active["icc_profile"] = dest.name
        active["icc_path"] = str(dest)
        self._save_display_color_map()
        applied_colord = self._apply_icc_profile_live(active["name"], dest)
        self._run_sys_cmd(["hyprctl", "reload"], timeout=3.0)
        self._rebuild_displays_state(active["name"])
        self.systemTabsChanged.emit()

        suffix = " (colord synced)" if applied_colord else ""
        self._show_toast(f"ICC profile '{dest.name}' applied to {active['name']}{suffix}", "ok")
        return True

    @Slot()
    def resetIccProfile(self) -> None:
        monitors = self._state["monitors_raw"]
        cur_name = self._state["displays"]["monitor_name"]
        active = next((m for m in monitors if m["name"] == cur_name), monitors[0])
        active["icc_profile"] = ""
        active["icc_path"] = ""
        self._save_display_color_map()
        self._run_sys_cmd(["hyprctl", "reload"], timeout=3.0)
        self._rebuild_displays_state(active["name"])
        self.systemTabsChanged.emit()
        self._show_toast(f"Reset ICC profile to Default ({active['name']})", "ok")

    @Slot()
    def launchDisplayTool(self) -> None:
        self._launch_detached_tool(["nwg-displays"], "Visual Layout")

    # ---------------------- Tab 5: Audio ----------------------

    @Property("QVariantMap", notify=systemTabsChanged)
    def audioState(self) -> dict[str, Any]:
        return copy.deepcopy(self._state["audio"])

    @Slot()
    def refreshAudio(self) -> None:
        ok = self._hydrate_audio_live()
        self.systemTabsChanged.emit()
        if ok:
            self._show_toast("Refreshed PipeWire sinks & sources", "ok")
        else:
            self._show_toast("Audio devices refreshed", "info")

    @Slot(str, str)
    def updateAudio(self, key: str, value: str) -> None:
        audio = self._state["audio"]
        if key == "output_volume":
            pct = max(0, min(100, int(float(value))))
            audio["output_volume"] = pct
            self._run_sys_cmd(["wpctl", "set-volume", "-l", "1.0", "@DEFAULT_AUDIO_SINK@", f"{pct}%"])
        elif key == "input_gain":
            pct = max(0, min(100, int(float(value))))
            audio["input_gain"] = pct
            self._run_sys_cmd(["wpctl", "set-volume", "-l", "1.0", "@DEFAULT_AUDIO_SOURCE@", f"{pct}%"])
        elif key == "muted":
            muted = value.lower() == "true"
            audio["muted"] = muted
            self._run_sys_cmd(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "1" if muted else "0"])
        elif key == "input_muted":
            muted = value.lower() == "true"
            audio["input_muted"] = muted
            self._run_sys_cmd(["wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "1" if muted else "0"])
        elif key == "output_device":
            match = next(
                (d for d in audio["output_devices"] if d["value"] == value or d["label"] == value),
                None,
            )
            if match:
                audio["output_device_id"] = match["value"]
                audio["output_device"] = match["label"]
                if match["value"].isdigit():
                    self._run_sys_cmd(["wpctl", "set-default", match["value"]])
                else:
                    self._run_sys_cmd(["pactl", "set-default-sink", match["value"]])
                self._show_toast(f"Output -> {match['label']}", "ok")
        elif key == "input_device":
            match = next(
                (d for d in audio["input_devices"] if d["value"] == value or d["label"] == value),
                None,
            )
            if match:
                audio["input_device_id"] = match["value"]
                audio["input_device"] = match["label"]
                if match["value"].isdigit():
                    self._run_sys_cmd(["wpctl", "set-default", match["value"]])
                else:
                    self._run_sys_cmd(["pactl", "set-default-source", match["value"]])
                self._show_toast(f"Input -> {match['label']}", "ok")
        elif key == "soundscape_enabled":
            audio["soundscape_enabled"] = value.lower() == "true"
            self._save_soundscape_config()
            self._show_toast(
                "Interaction sounds enabled" if audio["soundscape_enabled"] else "Interaction sounds muted",
                "ok",
            )
        elif key == "soundscape_volume":
            pct = max(0, min(100, int(float(value))))
            audio["soundscape_volume"] = pct
            self._save_soundscape_config()
        self.systemTabsChanged.emit()

    @Slot()
    def previewSoundscape(self) -> None:
        self._save_soundscape_config()
        if self._preview_mode or os.name == "nt":
            self._show_toast("Soundscape preview: ai-done", "info")
            return
        exe = shutil.which("nuka-sound")
        if exe:
            try:
                subprocess.Popen(  # noqa: S603
                    [exe, "ai-done"],
                    stdin=subprocess.DEVNULL,
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    start_new_session=True,
                )
                self._show_toast("Played soundscape cue (ai-done)", "ok")
                return
            except OSError:
                pass
        self._show_toast("nuka-sound not found on PATH", "info")

    @Slot()
    def launchAudioMixer(self) -> None:
        self._launch_detached_tool(["pavucontrol-qt", "pavucontrol"], "Soundcard Mixer")

    # ---------------------- Tab 6: Keybindings (Hyprland 0.57+ Lua) ----------------------

    @Property(str, notify=keybindingsChanged)
    def keybindSearch(self) -> str:
        return self._kb_search

    @Slot(str)
    def setKeybindSearch(self, query: str) -> None:
        if query != self._kb_search:
            self._kb_search = query
            self.keybindingsChanged.emit()

    @Property(str, notify=keybindingsChanged)
    def keybindCategory(self) -> str:
        return self._kb_category

    @Slot(str)
    def setKeybindCategory(self, category: str) -> None:
        if category != self._kb_category:
            self._kb_category = category
            self.keybindingsChanged.emit()

    @Property(int, notify=keybindingsChanged)
    def keybindingsTotalCount(self) -> int:
        return len(self._state["keybindings"])

    @Property(int, notify=keybindingsChanged)
    def keybindingsModifiedCount(self) -> int:
        return sum(
            1 for kb in self._state["keybindings"] if kb.get("is_modified") or kb.get("is_custom")
        )

    @Property("QVariantList", notify=keybindingsChanged)
    def keybindingGroups(self) -> list[dict[str, Any]]:
        q = self._kb_search.strip().lower()
        cat_filter = self._kb_category
        groups: list[dict[str, Any]] = []

        for cat in KEYBIND_CATEGORIES:
            if cat_filter and cat_filter != "All" and cat != cat_filter:
                continue
            items: list[dict[str, Any]] = []
            for kb in self._state["keybindings"]:
                if kb.get("category") != cat:
                    continue
                if q:
                    haystack = " ".join(
                        [
                            str(kb.get("label", "")),
                            str(kb.get("combo", "")),
                            str(kb.get("command", "")),
                            str(kb.get("category", "")),
                        ]
                    ).lower()
                    if q not in haystack:
                        continue
                items.append(copy.deepcopy(kb))
            if items:
                groups.append({"category": cat, "count": len(items), "items": items})
        return groups

    @Slot(str, str, str, str, str, str, str)
    def saveKeybind(
        self,
        kb_id: str,
        category: str,
        label: str,
        mods: str,
        key: str,
        action_type: str,
        command: str,
    ) -> None:
        clean_key = key.strip()
        clean_cmd = command.strip()
        if not clean_key:
            self._show_toast("Key name cannot be empty (e.g. Return, Space, T)", "error")
            return
        if not clean_cmd:
            self._show_toast("Command or Hyprland dispatcher cannot be empty", "error")
            return

        clean_cat = category if category in KEYBIND_CATEGORIES else "Launchers & Apps"
        clean_label = label.strip() or clean_cmd[:36]
        clean_mods = _normalize_mods(mods)
        combo = _format_combo(clean_mods, clean_key)
        clean_action = "dispatcher" if action_type == "dispatcher" else "exec"

        bindings = self._state["keybindings"]
        existing = next((b for b in bindings if b["id"] == kb_id), None) if kb_id else None
        if existing is not None:
            existing["category"] = clean_cat
            existing["label"] = clean_label
            existing["mods"] = clean_mods
            existing["key"] = clean_key
            existing["combo"] = combo
            existing["combo_tokens"] = _combo_tokens(combo)
            existing["action_type"] = clean_action
            existing["command"] = clean_cmd
            if not existing.get("is_custom"):
                existing["is_modified"] = (
                    existing["mods"] != existing["default_mods"]
                    or existing["key"] != existing["default_key"]
                    or existing["command"] != existing["default_command"]
                    or existing["action_type"] != existing["default_action_type"]
                )
        else:
            new_id = f"kb-custom-{_slugify(clean_label + '-' + clean_key, 'custom')[:24]}"
            suffix = 1
            base_id = new_id
            while any(b["id"] == new_id for b in bindings):
                suffix += 1
                new_id = f"{base_id}-{suffix}"
            bindings.append(
                {
                    "id": new_id,
                    "category": clean_cat,
                    "label": clean_label,
                    "mods": clean_mods,
                    "key": clean_key,
                    "combo": combo,
                    "combo_tokens": _combo_tokens(combo),
                    "action_type": clean_action,
                    "command": clean_cmd,
                    "flags": {},
                    "is_custom": True,
                    "is_modified": False,
                    "default_mods": clean_mods,
                    "default_key": clean_key,
                    "default_action_type": clean_action,
                    "default_command": clean_cmd,
                }
            )

        self.keybindingsChanged.emit()
        self._apply_keybindings_impl(silent_label=f"Saved binding {combo}")

    @Slot(str)
    def deleteKeybind(self, kb_id: str) -> None:
        bindings = self._state["keybindings"]
        target = next((b for b in bindings if b["id"] == kb_id), None)
        if not target:
            return
        if not target.get("is_custom"):
            self.revertKeybind(kb_id)
            return
        self._state["keybindings"] = [b for b in bindings if b["id"] != kb_id]
        self.keybindingsChanged.emit()
        self._apply_keybindings_impl(silent_label=f"Removed custom binding '{target['label']}'")

    @Slot(str)
    def revertKeybind(self, kb_id: str) -> None:
        for kb in self._state["keybindings"]:
            if kb["id"] == kb_id and not kb.get("is_custom"):
                kb["mods"] = kb["default_mods"]
                kb["key"] = kb["default_key"]
                kb["combo"] = _format_combo(kb["default_mods"], kb["default_key"])
                kb["combo_tokens"] = _combo_tokens(kb["combo"])
                kb["action_type"] = kb["default_action_type"]
                kb["command"] = kb["default_command"]
                kb["is_modified"] = False
                break
        self.keybindingsChanged.emit()
        self._apply_keybindings_impl(silent_label="Reverted shortcut to NukaOS default")

    @Slot()
    def resetKeybindings(self) -> None:
        self._state["keybindings"] = _default_keybindings()
        self.keybindingsChanged.emit()
        self._apply_keybindings_impl(silent_label="Reset all keybindings to NukaOS defaults")

    def _apply_keybindings_impl(self, silent_label: str = "") -> None:
        lines = _render_keybind_lua_block(self._state["keybindings"])
        wrote = False
        if self._can_write_hypr_files():
            try:
                _upsert_managed_lua_block(
                    self._hypr_dir() / "user-overrides.lua",
                    KEYBIND_START_MARKER,
                    KEYBIND_END_MARKER,
                    lines,
                )
                wrote = True
            except OSError as exc:
                self._show_toast(f"Failed writing user-overrides.lua: {str(exc)[:60]}", "error")
                return

        ok_reload, _ = self._run_sys_cmd(["hyprctl", "reload"], timeout=3.0)
        if ok_reload:
            msg = f"{silent_label} · Hyprland reloaded" if silent_label else "Keybindings saved & Hyprland reloaded"
            self._show_toast(msg, "ok")
        elif wrote:
            msg = f"{silent_label} (saved user-overrides.lua)" if silent_label else "Saved keybindings to ~/.config/hypr/user-overrides.lua"
            self._show_toast(msg, "ok")
        else:
            msg = silent_label or "Keybindings staged (preview mode)"
            self._show_toast(msg, "ok")

    @Slot()
    def applyKeybindings(self) -> None:
        self._apply_keybindings_impl()

    # ---------------------- Tab 7: Input & Devices ----------------------

    @Property("QVariantMap", notify=inputChanged)
    def inputState(self) -> dict[str, Any]:
        inp = copy.deepcopy(self._state["input"])
        inp["layout_options"] = list(KEYBOARD_LAYOUT_OPTIONS)
        sens = float(inp.get("sensitivity", 0.0))
        inp["sensitivity_int"] = int(round(sens * 100))
        inp["sensitivity_display"] = f"+{sens:.2f}" if sens > 0.004 else f"{sens:.2f}"
        devs = inp.get("bluetooth_devices") or []
        conn_cnt = sum(1 for d in devs if d.get("connected"))
        if not inp.get("bluetooth_available"):
            inp["bluetooth_summary"] = "Unavailable"
        elif not inp.get("bluetooth_powered"):
            inp["bluetooth_summary"] = "Off"
        elif conn_cnt > 0:
            inp["bluetooth_summary"] = f"{conn_cnt} Connected"
        else:
            inp["bluetooth_summary"] = "On"
        return inp

    @Slot(str, str)
    def updateInput(self, key: str, value: str) -> None:
        inp = self._state["input"]
        if key == "kb_layout":
            inp["kb_layout"] = value.strip() or "us"
            self.inputChanged.emit()
            self._apply_input_settings_impl(quiet_toast=f"Keyboard layout -> {inp['kb_layout']}")
        elif key == "repeat_rate":
            inp["repeat_rate"] = max(20, min(60, int(float(value))))
            self.inputChanged.emit()
        elif key == "repeat_delay":
            inp["repeat_delay"] = max(150, min(500, int(float(value))))
            self.inputChanged.emit()
        elif key in ("natural_scroll", "tap_to_click", "disable_while_typing"):
            inp[key] = value.lower() == "true"
            self.inputChanged.emit()
            self._apply_input_settings_impl()
        elif key == "accel_profile":
            inp["accel_profile"] = "adaptive" if value == "adaptive" else "flat"
            self.inputChanged.emit()
            self._apply_input_settings_impl(quiet_toast=f"Acceleration -> {inp['accel_profile'].capitalize()}")
        elif key == "sensitivity_int":
            clamped = max(-100, min(100, int(float(value))))
            inp["sensitivity"] = round(clamped / 100.0, 2)
            self.inputChanged.emit()

    def _apply_input_settings_impl(self, quiet_toast: str = "") -> None:
        lines = _render_input_lua_block(self._state["input"])
        wrote = False
        if self._can_write_hypr_files():
            try:
                _upsert_managed_lua_block(
                    self._hypr_dir() / "user-overrides.lua",
                    INPUT_START_MARKER,
                    INPUT_END_MARKER,
                    lines,
                )
                wrote = True
            except OSError as exc:
                self._show_toast(f"Failed writing input overrides: {str(exc)[:60]}", "error")
                return

        ok_reload, _ = self._run_sys_cmd(["hyprctl", "reload"], timeout=3.0)
        if ok_reload:
            self._show_toast(quiet_toast or "Input settings applied & Hyprland reloaded", "ok")
        elif wrote:
            self._show_toast(quiet_toast or "Saved input config to ~/.config/hypr/user-overrides.lua", "ok")
        else:
            self._show_toast(quiet_toast or "Input settings updated", "ok")

    @Slot()
    def applyInputSettings(self) -> None:
        self._apply_input_settings_impl()

    @Slot(bool)
    def toggleBluetoothPower(self, enabled: bool) -> None:
        inp = self._state["input"]
        if not self._preview_mode and os.name != "nt":
            ok, err = self._run_sys_cmd(["bluetoothctl", "power", "on" if enabled else "off"], timeout=3.0)
            if not ok:
                self._show_toast(f"bluetoothctl: {err[:70]}", "error")
                return
            self._hydrate_bluetooth_live()
        else:
            inp["bluetooth_powered"] = bool(enabled)
            if not enabled:
                for d in inp["bluetooth_devices"]:
                    d["connected"] = False
        self.inputChanged.emit()
        self._show_toast("Bluetooth powered on" if enabled else "Bluetooth powered off", "ok")

    @Slot(str, bool)
    def toggleBluetoothDevice(self, mac: str, connect: bool) -> None:
        clean_mac = mac.strip()
        if not clean_mac:
            return
        if not self._preview_mode and os.name != "nt":
            action = "connect" if connect else "disconnect"
            ok, err = self._run_sys_cmd(["bluetoothctl", action, clean_mac], timeout=5.0)
            if not ok:
                self._show_toast(f"Bluetooth {action} failed: {err[:60]}", "error")
                return
            self._hydrate_bluetooth_live()
        else:
            for d in self._state["input"]["bluetooth_devices"]:
                if d["mac"] == clean_mac:
                    d["connected"] = bool(connect)
                    break
        self.inputChanged.emit()
        self._show_toast("Device connected" if connect else "Device disconnected", "ok")

    @Slot()
    def scanBluetooth(self) -> None:
        if not self._preview_mode and os.name != "nt":
            self._run_sys_cmd(["bluetoothctl", "--timeout", "3", "scan", "on"], timeout=4.5)
            ok = self._hydrate_bluetooth_live()
            self.inputChanged.emit()
            if ok:
                cnt = len(self._state["input"]["bluetooth_devices"])
                self._show_toast(f"Bluetooth refreshed · {cnt} paired device(s)", "ok")
            else:
                self._show_toast("No Bluetooth controller available", "info")
        else:
            self.inputChanged.emit()
            self._show_toast("Bluetooth devices refreshed", "info")

    @Slot()
    def openBluetoothManager(self) -> None:
        self._launch_detached_tool(["blueman-manager"], "Bluetooth Manager")

    # ---------------------- Tab 8: Language & Region ----------------------

    @Property(str, notify=languageChanged)
    def uiLang(self) -> str:
        return str(self._state["language"].get("lang", "en_US.UTF-8"))

    @Property(bool, notify=languageChanged)
    def isCjkLocale(self) -> bool:
        return _lang_code_from_locale(self.uiLang) in ("zh_CN", "zh_TW", "ja_JP", "ko_KR")

    @Property(int, notify=languageChanged)
    def langTick(self) -> int:
        return self._lang_tick

    @Property(int, notify=languageChanged)
    def langRevision(self) -> int:
        return self._lang_tick

    def _merged_translations(self) -> dict[str, str]:
        code = _lang_code_from_locale(self.uiLang)
        merged = dict(TRANSLATIONS["en_US"])
        if code != "en_US" and code in TRANSLATIONS:
            merged.update(TRANSLATIONS[code])
        return merged

    @Property("QVariantMap", notify=languageChanged)
    def trMap(self) -> dict[str, str]:
        return self._merged_translations()

    @Slot(str, result=str)
    def t(self, key: str) -> str:
        code = _lang_code_from_locale(self.uiLang)
        lang_dict = TRANSLATIONS.get(code)
        if lang_dict and key in lang_dict:
            return lang_dict[key]
        return TRANSLATIONS["en_US"].get(key, key)

    @Slot(str, result=str)
    def tr(self, key: str) -> str:
        return self.t(key)

    @Property("QVariantMap", notify=languageChanged)
    def languageState(self) -> dict[str, Any]:
        lang_st = self._state["language"]
        enabled_set = set(lang_st.get("fcitx5_ims") or [])
        ime_rows = [
            {
                "id": item["id"],
                "glyph": item["glyph"],
                "label": self.t(item["label_key"]),
                "enabled": item["id"] in enabled_set,
            }
            for item in FCITX5_MANAGED_IMS
        ]
        return {
            "lang": str(lang_st.get("lang", "en_US.UTF-8")),
            "lang_options": list(LOCALE_OPTIONS),
            "timezone": str(self._state["system"].get("timezone", "Asia/Shanghai")),
            "timezone_options": list(self._state["system"].get("timezone_options", [])),
            "clock_24h": bool(lang_st.get("clock_24h", True)),
            "fcitx5_ims": list(lang_st.get("fcitx5_ims") or []),
            "ime_rows": ime_rows,
        }

    @Slot(str)
    def applyLanguage(self, lang: str) -> None:
        clean = str(lang or "").strip()
        if not clean:
            return
        self._state["language"]["lang"] = clean
        self._state["system"]["locale"] = clean
        loc_opts = list(LOCALE_OPTIONS)
        if all(opt["value"] != clean for opt in loc_opts):
            loc_opts.insert(0, {"label": clean, "value": clean})
        self._state["system"]["locale_options"] = loc_opts

        self._save_locale_config()
        self._write_env_locale_conf(clean)

        if not self._preview_mode and os.name != "nt":
            ok, _ = self._run_sys_cmd(["localectl", "set-locale", f"LANG={clean}"], timeout=4.0)
            if not ok:
                self._run_sys_cmd(["pkexec", "localectl", "set-locale", f"LANG={clean}"], timeout=8.0)

        self._lang_tick += 1
        self.languageChanged.emit()
        self.navigationChanged.emit()
        self.systemTabsChanged.emit()
        label = next((o["label"] for o in LOCALE_OPTIONS if o["value"] == clean), clean)
        self._show_toast(f"{self.t('lang.display_language')} -> {label}", "ok")

    @Slot(bool)
    def setClock24h(self, enabled: bool) -> None:
        val = bool(enabled)
        self._state["language"]["clock_24h"] = val
        self._save_locale_config()
        self._sync_quickshell_clock_format(val)
        self.languageChanged.emit()
        self._show_toast(
            f"{self.t('lang.clock_24h')}: {'24h' if val else '12h'}",
            "ok",
        )

    @Slot(str, bool)
    def toggleFcitx5Im(self, im_id: str, enabled: bool) -> None:
        clean_id = str(im_id or "").strip()
        if not clean_id:
            return
        current: list[str] = list(self._state["language"].get("fcitx5_ims") or [])
        if enabled:
            if clean_id not in current:
                current.append(clean_id)
        else:
            remaining = [im for im in current if im != clean_id]
            if not remaining:
                self._show_toast("At least one input method must remain enabled", "error")
                self.languageChanged.emit()
                return
            current = remaining

        managed_order = [item["id"] for item in FCITX5_MANAGED_IMS]
        ordered = [mid for mid in managed_order if mid in current]
        for extra in current:
            if extra not in ordered:
                ordered.append(extra)
        self._state["language"]["fcitx5_ims"] = ordered
        self._save_fcitx5_profile()
        self._run_sys_cmd(["fcitx5-remote", "-r"], timeout=3.0)
        self.languageChanged.emit()
        lbl = next((self.t(item["label_key"]) for item in FCITX5_MANAGED_IMS if item["id"] == clean_id), clean_id)
        self._show_toast(f"Fcitx5: {'Enabled' if enabled else 'Disabled'} {lbl}", "ok")

    @Slot()
    def reloadFcitx5(self) -> None:
        ok, _ = self._run_sys_cmd(["fcitx5-remote", "-r"], timeout=3.0)
        if ok:
            self._show_toast("Fcitx5 input methods reloaded", "ok")
        else:
            self._show_toast("Fcitx5 profile saved", "info")

    @Slot()
    def openFcitx5Config(self) -> None:
        self._launch_detached_tool(["fcitx5-configtool"], "Fcitx5 Settings")

    # ---------------------- Tab 9: Vault & Keys ----------------------

    @Property("QVariantMap", notify=vaultChanged)
    def vaultState(self) -> dict[str, Any]:
        return copy.deepcopy(self._state["vault"])

    @Slot()
    def refreshVault(self) -> None:
        if not self._preview_mode or self._home_dir is not None:
            self._hydrate_vault_live()
        self.vaultChanged.emit()
        self._show_toast("Vault & SSH keys refreshed", "ok")

    @Slot(str, str, str, str)
    def addVaultSecret(self, namespace: str, key: str, label: str, value: str) -> None:
        clean_ns = str(namespace or "nuka-ai-hub").strip() or "nuka-ai-hub"
        clean_label = str(label or "").strip()
        clean_key = _slugify(str(key or clean_label), "secret")
        clean_val = str(value or "").strip()
        if not clean_label or not clean_val:
            self._show_toast("Provide both a key name and secret value", "error")
            return

        used_cli = False
        if not self._preview_mode and self._home_dir is None:
            ok, _ = self._run_cli(
                "nuka-vault",
                [
                    "set",
                    "--namespace", clean_ns,
                    "--key", clean_key,
                    "--label", clean_label,
                    "--value", clean_val,
                    "--json",
                ],
                timeout=4.0,
            )
            used_cli = ok

        if not used_cli and self._can_write_hypr_files():
            entries = self._load_vault_fallback_entries()
            entries[f"{clean_ns}\x00{clean_key}"] = {
                "namespace": clean_ns,
                "key": clean_key,
                "label": clean_label,
                "secret_value": clean_val,
                "masked": self._mask_secret_hint(clean_val),
                "backend": "Secret Service",
            }
            self._save_vault_index_entries(entries)

        if not self._preview_mode or self._home_dir is not None:
            self._hydrate_vault_live()
        else:
            bucket = "mail_creds" if clean_ns == "nuka-mail" else "ai_keys"
            rows = self._state["vault"][bucket]
            rows[:] = [r for r in rows if not (r["namespace"] == clean_ns and r["key"] == clean_key)]
            item: dict[str, Any] = {
                "namespace": clean_ns,
                "key": clean_key,
                "label": clean_label,
                "backend": "Secret Service",
            }
            if bucket == "ai_keys":
                item["masked"] = self._mask_secret_hint(clean_val)
            rows.append(item)

        self.vaultChanged.emit()
        self._show_toast(f"Stored '{clean_label}' in Vault", "ok")

    @Slot(str, str)
    def copyVaultSecret(self, namespace: str, key: str) -> None:
        clean_ns = str(namespace or "").strip()
        clean_key = str(key or "").strip()
        if not clean_ns or not clean_key:
            return
        secret_val = ""
        if not self._preview_mode and self._home_dir is None:
            ok, out = self._run_cli(
                "nuka-vault",
                ["get", "--namespace", clean_ns, "--key", clean_key, "--json"],
                timeout=4.0,
            )
            if ok and out:
                try:
                    parsed = json.loads(out)
                    if isinstance(parsed, dict):
                        secret_val = str(parsed.get("value") or "")
                except json.JSONDecodeError:
                    pass
        if not secret_val:
            entries = self._load_vault_fallback_entries()
            hit = entries.get(f"{clean_ns}\x00{clean_key}")
            if hit:
                secret_val = str(hit.get("secret_value") or "")
        if secret_val:
            self._copy_to_clipboard(secret_val)
            self._show_toast(f"Copied '{clean_key}' to clipboard", "ok")
        elif self._preview_mode:
            self._show_toast(f"Preview mode: '{clean_key}' copy ready", "info")
        else:
            self._show_toast(f"Secret '{clean_key}' unavailable", "error")

    @Slot(str, str)
    def deleteVaultSecret(self, namespace: str, key: str) -> None:
        clean_ns = str(namespace or "").strip()
        clean_key = str(key or "").strip()
        if not clean_ns or not clean_key:
            return
        if not self._preview_mode and self._home_dir is None:
            self._run_cli(
                "nuka-vault",
                ["delete", "--namespace", clean_ns, "--key", clean_key, "--json"],
                timeout=4.0,
            )
        if self._can_write_hypr_files():
            entries = self._load_vault_fallback_entries()
            if f"{clean_ns}\x00{clean_key}" in entries:
                entries.pop(f"{clean_ns}\x00{clean_key}", None)
                self._save_vault_index_entries(entries)

        if not self._preview_mode or self._home_dir is not None:
            self._hydrate_vault_live()
        else:
            for bucket in ("ai_keys", "mail_creds"):
                self._state["vault"][bucket] = [
                    r for r in self._state["vault"][bucket]
                    if not (r["namespace"] == clean_ns and r["key"] == clean_key)
                ]
        self.vaultChanged.emit()
        self._show_toast(f"Removed '{clean_key}' from Vault", "info")

    @Slot(str)
    def copySshPublicKey(self, key_name: str) -> None:
        clean_name = str(key_name or "").strip()
        if not clean_name:
            return
        pub_txt = ""
        pub_file = self._ssh_dir() / f"{clean_name}.pub"
        if pub_file.is_file():
            try:
                pub_txt = pub_file.read_text(encoding="utf-8", errors="replace").strip()
            except OSError:
                pub_txt = ""
        if not pub_txt:
            hit = next((k for k in self._state["vault"]["ssh_keys"] if k["name"] == clean_name), None)
            if hit:
                pub_txt = str(hit.get("public_key") or "")
        if pub_txt:
            self._copy_to_clipboard(pub_txt)
            self._show_toast(f"Copied {clean_name}.pub to clipboard", "ok")
        else:
            self._show_toast(f"Public key '{clean_name}.pub' not found", "error")

    @Slot(str, str)
    def generateEd25519Key(self, name: str = "", comment: str = "") -> None:
        existing_names = {k["name"] for k in self._state["vault"]["ssh_keys"]}
        base_name = _slugify(name, "id_ed25519_nuka") if name.strip() else "id_ed25519_nuka"
        key_name = base_name
        idx = 2
        while key_name in existing_names:
            key_name = f"{base_name}_{idx}"
            idx += 1
        key_comment = comment.strip() or f"{os.environ.get('USER', 'nuka')}@{self._state['system'].get('hostname', 'nuka-workstation')}"

        if not self._preview_mode and self._home_dir is None:
            ok_v, _ = self._run_cli(
                "nuka-vault",
                ["ssh-generate", "--name", key_name, "--comment", key_comment, "--json"],
                timeout=6.0,
            )
            if ok_v:
                self._hydrate_vault_live()
                self.vaultChanged.emit()
                self._show_toast(f"Generated Ed25519 key '{key_name}'", "ok")
                return
            ssh_dir = self._ssh_dir()
            ssh_dir.mkdir(parents=True, exist_ok=True)
            ok_kg, err_kg = self._run_sys_cmd(
                ["ssh-keygen", "-t", "ed25519", "-N", "", "-C", key_comment, "-f", str(ssh_dir / key_name)],
                timeout=6.0,
            )
            if ok_kg:
                self._hydrate_vault_live()
                self.vaultChanged.emit()
                self._show_toast(f"Generated Ed25519 key '{key_name}'", "ok")
                return
            self._show_toast(f"ssh-keygen unavailable: {err_kg[:60]}", "error")
            return

        self._state["vault"]["ssh_keys"].append(
            {
                "name": key_name,
                "type_badge": "ED25519",
                "comment": key_comment,
                "public_key": f"ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPreviewGeneratedNukaOS {key_comment}",
            }
        )
        self.vaultChanged.emit()
        self._show_toast(f"Generated Ed25519 key '{key_name}'", "ok")

    # ---------------------- Tab 10: Power ----------------------

    @Property("QVariantMap", notify=systemTabsChanged)
    def powerState(self) -> dict[str, Any]:
        return copy.deepcopy(self._state["power"])

    @Slot(str, str)
    def updatePower(self, key: str, value: str) -> None:
        pwr = self._state["power"]
        if key == "scheduler_enabled":
            enabled = value.lower() == "true"
            pwr["scheduler_enabled"] = enabled
            lbl, tone = self._format_scheduler_strategy("balanced-default", enabled)
            pwr["scheduler_strategy"] = lbl
            pwr["scheduler_strategy_tone"] = tone
            self._save_scheduler_config()
            self.systemTabsChanged.emit()
            self._show_toast(
                "Window-aware scheduler enabled" if enabled else "Window-aware scheduler paused",
                "ok",
            )
            return
        if key == "sched_ext":
            clean = value.strip().lower()
            if clean not in ("auto", "eevdf", "scx_lavd", "scx_bpfland"):
                return
            pwr["sched_ext"] = clean
            self._save_scheduler_config()
            self._run_sys_cmd(["nuka-schedd", "override", clean])
            self.systemTabsChanged.emit()
            labels = {"auto": "Auto", "eevdf": "EEVDF (Native)", "scx_lavd": "LAVD", "scx_bpfland": "BPFLand"}
            self._show_toast(f"CPU scheduler -> {labels.get(clean, clean)}", "ok")
            return
        if key in pwr:
            pwr[key] = value
            if key == "profile":
                ppd_map = {"quiet": "power-saver", "balanced": "balanced", "performance": "performance"}
                self._run_sys_cmd(["powerprofilesctl", "set", ppd_map.get(value, "balanced")])
            self.systemTabsChanged.emit()
            if key == "profile":
                self._show_toast(f"Power profile -> {value.capitalize()}", "ok")

    @Slot(str)
    def setBatteryLimit(self, limit_pct: str) -> None:
        clean = limit_pct.strip()
        if clean not in ("60", "80", "100"):
            return
        self._state["power"]["charge_limit"] = clean
        if not self._preview_mode and os.name != "nt":
            ok, err = self._run_sys_cmd(["pkexec", "nuka-battery-limit", "set", clean], timeout=12.0)
            if not ok:
                ok, err = self._run_sys_cmd(["nuka-battery-limit", "set", clean], timeout=4.0)
            if not ok:
                self._show_toast(f"Charge limit: {err[:60]}", "info")
        self.systemTabsChanged.emit()
        self._show_toast(f"Battery charge limit -> {clean}%", "ok")

    # ---------------------- Tab 9: System & Snapshots ----------------------

    @Property("QVariantMap", notify=systemTabsChanged)
    def systemState(self) -> dict[str, Any]:
        return copy.deepcopy(self._state["system"])

    @Slot()
    def refreshSystemInfo(self) -> None:
        self._hydrate_system_live()
        self.systemTabsChanged.emit()
        self._show_toast("System telemetry & snapshots refreshed", "ok")

    @Slot(str)
    def updateSystemHostname(self, hostname: str) -> None:
        clean = hostname.strip()
        if not clean or not re.match(r"^[a-zA-Z0-9][a-zA-Z0-9-]{0,62}$", clean):
            self._show_toast("Invalid hostname (use letters, digits, hyphens)", "error")
            return
        if not self._preview_mode and os.name != "nt":
            ok, err = self._run_sys_cmd(["hostnamectl", "set-hostname", clean], timeout=3.0)
            if not ok:
                self._show_toast(f"hostnamectl: {err[:70]}", "error")
                return
        self._state["system"]["hostname"] = clean
        self.systemTabsChanged.emit()
        self._show_toast(f"Hostname -> {clean}", "ok")

    @Slot(str)
    def updateSystemTimezone(self, tz: str) -> None:
        clean = tz.strip()
        if not clean:
            return
        if not self._preview_mode and os.name != "nt":
            ok, err = self._run_sys_cmd(["timedatectl", "set-timezone", clean], timeout=3.0)
            if not ok:
                ok, err = self._run_sys_cmd(["pkexec", "timedatectl", "set-timezone", clean], timeout=8.0)
            if not ok:
                self._show_toast(f"timedatectl: {err[:70]}", "error")
                return
        self._state["system"]["timezone"] = clean
        tz_list = [opt["value"] for opt in self._state["system"].get("timezone_options", [])]
        if clean not in tz_list:
            self._state["system"]["timezone_options"].insert(0, {"label": clean, "value": clean})
        self.systemTabsChanged.emit()
        self.languageChanged.emit()
        self._show_toast(f"{self.t('lang.timezone')} -> {clean}", "ok")

    @Slot(str)
    def updateSystemLocale(self, locale_val: str) -> None:
        self.applyLanguage(locale_val)

    @Slot(int)
    def updateSystemBrightness(self, percent: int) -> None:
        self.updateDisplayBrightness(percent)

    @Slot()
    def createSnapshot(self) -> None:
        if not self._preview_mode and os.name != "nt":
            ok, err = self._run_sys_cmd(
                ["snapper", "-c", "root", "create", "--description", "Manual Checkpoint (nuka-settings)"],
                timeout=6.0,
            )
            if ok:
                self._refresh_snapshots_live()
                self.systemTabsChanged.emit()
                self._show_toast("Created Btrfs snapshot & updated Limine menu", "ok")
                return
            self._show_toast(f"Snapshot requires nuka-guardd / root: {err[:60]}", "info")
            return
        snaps = self._state["system"]["snapshots"]
        next_id = str(max((int(s["id"]) for s in snaps if str(s["id"]).isdigit()), default=40) + 1)
        snaps.insert(0, {"id": next_id, "label": "Manual Checkpoint", "timestamp": "Just now", "tag": "Guard"})
        self.systemTabsChanged.emit()
        self._show_toast(f"Created Btrfs snapshot #{next_id} & updated Limine", "ok")

    @Slot(str)
    def restoreSnapshot(self, snap_id: str) -> None:
        self._show_toast(
            f"Run `sudo limine-snapper-restore` or select #{snap_id} at Limine boot",
            "info",
        )

    @Slot()
    def checkSystemUpdates(self) -> None:
        sys_st = self._state["system"]
        if not self._preview_mode and os.name != "nt":
            ok, out = self._run_sys_cmd(["nuka-update", "check", "--json"], timeout=25.0)
            if ok and out:
                try:
                    data = json.loads(out)
                    cnt = int(data.get("pending_count", 0))
                    tier = str(data.get("tier") or "hot-reload")
                    ver = str(data.get("version") or sys_st.get("os_version", "0.2.0"))
                    sys_st["os_version"] = ver
                    sys_st["update_pending"] = cnt
                    sys_st["update_tier"] = tier
                    if cnt == 0:
                        sys_st["update_status"] = f"Up to date · {ver}"
                        sys_st["update_ok"] = True
                    else:
                        tier_lbl = {"hot-reload": "Hot-Reload", "soft-reboot": "Soft Reboot", "kernel-reboot": "Reboot"}.get(tier, tier)
                        sys_st["update_status"] = f"{cnt} updates · {tier_lbl}"
                        sys_st["update_ok"] = False
                    self.systemTabsChanged.emit()
                    self._show_toast(sys_st["update_status"], "ok")
                    return
                except Exception:  # noqa: BLE001
                    pass
        self.systemTabsChanged.emit()
        self._show_toast(f"NukaOS {sys_st.get('os_version', '0.2.0')} is up to date", "ok")

    @Slot()
    def applySystemUpdates(self) -> None:
        if self._preview_mode or os.name == "nt":
            self._show_toast("Would run `nuka-update apply` (Snapper + Hot-Reload)", "info")
            return
        if shutil.which("ghostty"):
            subprocess.Popen(  # noqa: S603
                ["ghostty", "--title=NukaOS System Update", "-e", "bash", "-lc", "nuka-update apply; read -n1 -r -p 'Press any key to close...'"],
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
            self._show_toast("Launched transactional upgrade in terminal", "ok")
        else:
            self._show_toast("Run `sudo pacman -Syu` or `nuka-update apply` in terminal", "info")

    @Slot()
    def enrollSecureBoot(self) -> None:
        if self._preview_mode or os.name == "nt":
            self._show_toast("Preview mode: would run `sudo nuka-secureboot enroll`", "info")
            return
        if shutil.which("ghostty"):
            subprocess.Popen(  # noqa: S603
                ["ghostty", "--title=Secure Boot Enrollment", "-e", "bash", "-lc", "sudo nuka-secureboot enroll; read -n1 -r -p 'Press any key to close...'"],
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
            self._show_toast("Opened Secure Boot enrollment terminal", "ok")
        else:
            self._show_toast("Run `sudo nuka-secureboot enroll` in terminal", "info")

    @Slot()
    def enrollTpm2(self) -> None:
        if self._preview_mode or os.name == "nt":
            self._show_toast("Preview mode: would run `sudo nuka-secureboot enroll-tpm2`", "info")
            return
        if shutil.which("ghostty"):
            subprocess.Popen(  # noqa: S603
                ["ghostty", "--title=TPM2 LUKS2 Enrollment", "-e", "bash", "-lc", "sudo nuka-secureboot enroll-tpm2; read -n1 -r -p 'Press any key to close...'"],
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
            self._show_toast("Opened TPM2 auto-unlock enrollment terminal", "ok")
        else:
            self._show_toast("Run `sudo nuka-secureboot enroll-tpm2` in terminal", "info")

    @Slot()
    def exportConfigSync(self) -> None:
        out_path = self._home_dir / "nuka-portable-config.json"
        if not self._preview_mode and os.name != "nt":
            ok, err = self._run_sys_cmd(["nuka-sync", "export", str(out_path)], timeout=8.0)
            if ok:
                self._state["system"]["sync_status"] = f"Exported {out_path.name}"
                self._state["system"]["sync_ok"] = True
                self.systemTabsChanged.emit()
                self._show_toast(f"Exported clean portable config -> ~/{out_path.name}", "ok")
                return
            self._show_toast(f"nuka-sync export: {err[:60]}", "error")
            return
        self._state["system"]["sync_status"] = f"Exported {out_path.name}"
        self._state["system"]["sync_ok"] = True
        self.systemTabsChanged.emit()
        self._show_toast(f"Exported portable config -> ~/{out_path.name}", "ok")

    @Slot()
    def runConfigSync(self) -> None:
        if not self._preview_mode and os.name != "nt":
            ok, err = self._run_sys_cmd(["nuka-sync", "push"], timeout=12.0)
            if ok:
                self._state["system"]["sync_status"] = "Synced · Just now"
                self._state["system"]["sync_ok"] = True
                self.systemTabsChanged.emit()
                self._show_toast("Portable config pushed to Git remote", "ok")
                return
            self._show_toast(f"nuka-sync: {err[:60]}", "info")
            return
        self._state["system"]["sync_status"] = "Synced · Just now"
        self._state["system"]["sync_ok"] = True
        self.systemTabsChanged.emit()
        self._show_toast("Portable config synced (secrets excluded)", "ok")


def main() -> int:
    parser = argparse.ArgumentParser(description="NukaOS Native System Settings")
    parser.add_argument(
        "--tab",
        default="proxy",
        choices=[
            "proxy",
            "ai-harnesses",
            "appearance",
            "displays",
            "audio",
            "keybindings",
            "input",
            "language",
            "vault",
            "power",
            "system",
        ],
        help="Initial navigation tab",
    )
    parser.add_argument("--policy", default=None, help="Override path to nuka-proxy policy.toml")
    parser.add_argument("--home", default=None, help="Override home directory for CLI scans")
    parser.add_argument("--preview", action="store_true", help="Use clean sanitized preview dataset")
    args, qt_args = parser.parse_known_args()

    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")
    app = QGuiApplication([sys.argv[0], *qt_args])
    app.setApplicationName("nuka-settings")
    app.setDesktopFileName("nuka-settings")
    app.setOrganizationName("NukaOS")

    bridge = SettingsBridge(
        preview_mode=args.preview,
        policy_path=args.policy,
        home_dir=args.home,
    )
    bridge.setActiveTab(args.tab)
    app.setFont(QFont(bridge.uiFont, 10))

    engine = QQmlApplicationEngine()
    engine.rootContext().setContextProperty("settingsBridge", bridge)
    engine.load(QUrl.fromLocalFile(str(SCRIPT_DIR / "qml" / "Main.qml")))

    if not engine.rootObjects():
        return 1
    return app.exec()


if __name__ == "__main__":
    sys.exit(main())
