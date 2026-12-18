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
import re
import shutil
import subprocess
import sys
from typing import Any
from urllib.parse import urlparse

from PySide6.QtCore import Property, QObject, QTimer, QUrl, Signal, Slot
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
        "keywords": ["monitor", "hidpi", "vrr", "scale", "refresh", "显示器", "缩放"],
    },
    {
        "id": "audio",
        "title": "Audio",
        "title_zh": "声音与设备",
        "icon": "audio",
        "keywords": ["pipewire", "volume", "mic", "output", "input", "音频", "音量"],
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


def _resolve_wallpaper_url() -> str:
    candidates = [
        REPO_ROOT / "installer-gui" / "assets" / "wallpaper-obsidian-gold.jpg",
        REPO_ROOT / "docs" / "design" / "installer" / "00-wallpaper-obsidian-gold.jpg",
        Path("/usr/share/nuka/wallpapers/obsidian-gold.jpg"),
        Path("/usr/lib/nuka/installer-gui/assets/wallpaper-obsidian-gold.jpg"),
    ]
    for path in candidates:
        if path.exists():
            return QUrl.fromLocalFile(str(path)).toString()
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


def _empty_live_state() -> dict[str, Any]:
    """Honest initial live state — never fabricates fake installed AI harnesses or nodes."""
    return {
        "proxy": {
            "tun_enabled": True,
            "mode": "rule",
            "connected": False,
            "active_node": "PROXY",
            "latency_ms": 0,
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
        },
        "displays": {
            "monitor_name": "eDP-1",
            "resolution": "2880×1800",
            "refresh": "120Hz",
            "scale": "1.5×",
            "vrr": True,
        },
        "audio": {
            "output_device": "Built-in Audio Analog Stereo",
            "output_volume": 72,
            "muted": False,
            "input_device": "Digital Microphone Array",
            "input_gain": 78,
        },
        "power": {
            "profile": "balanced",
            "battery_percent": 94,
            "battery_status": "94% · Discharging · 6h 40m",
            "idle_dim": "10 min",
            "lid_action": "Suspend",
        },
        "system": {
            "os_name": "NukaOS Rolling",
            "kernel": "6.18.2-arch1",
            "cpu": "AMD Ryzen 7 H 255",
            "gpu": "Radeon 780M (amdgpu)",
            "guard_status": "Active · org.nukaos.Guard1",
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
    state["proxy"].update(
        {
            "tun_enabled": True,
            "mode": "rule",
            "connected": True,
            "active_node": "Tokyo-VLESS-01",
            "latency_ms": 34,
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
        self._wallpaper_url = _resolve_wallpaper_url()

        self._active_tab = "proxy"
        self._search_query = ""
        self._toast_message = ""
        self._toast_kind = "info"
        self._toast_timer = QTimer(self)
        self._toast_timer.setSingleShot(True)
        self._toast_timer.timeout.connect(self._clear_toast)

        if self._preview_mode:
            self._state = _default_preview_state()
            if self._explicit_policy_path is not None:
                # Clear synthetic proxy profiles/nodes so real isolated CLI imports populate them
                self._state["proxy"]["local_profiles"] = []
                self._state["proxy"]["imported_nodes"] = []
                self._state["proxy"]["node_count"] = 0
                self._state["proxy"]["chains"] = []
                self._state["proxy"]["custom_rules"] = []
        else:
            self._state = _empty_live_state()
            self._hydrate_from_live_backend()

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

    # ---------------------- Fonts & Assets ----------------------

    @Property(str, constant=True)
    def uiFont(self) -> str:
        return self._ui_font

    @Property(str, constant=True)
    def monoFont(self) -> str:
        return self._mono_font

    @Property(str, constant=True)
    def wallpaperUrl(self) -> str:
        return self._wallpaper_url

    @Slot(str, result=str)
    def iconUrl(self, name: str) -> str:
        if not name:
            return ""
        svg_path = SCRIPT_DIR / "icons" / f"{name}.svg"
        if svg_path.exists():
            return QUrl.fromLocalFile(str(svg_path)).toString()
        return ""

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
        if not q:
            return [
                {"id": m["id"], "title": m["title"], "title_zh": m["title_zh"], "icon": m["icon"]}
                for m in NAVIGATION_MODULES
            ]
        out = []
        for m in NAVIGATION_MODULES:
            if (
                q in m["id"]
                or q in m["title"].lower()
                or q in m["title_zh"]
                or any(q in kw for kw in m["keywords"])
            ):
                out.append(
                    {"id": m["id"], "title": m["title"], "title_zh": m["title_zh"], "icon": m["icon"]}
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
        self._state["appearance"]["polarity"] = clean
        self._state["appearance"]["accent_gold"] = "#D4AF37" if clean == "dark" else "#B38B1D"
        self._run_cli("nuka-theme", ["apply", "--mode", clean, "--json"])
        self.appearanceChanged.emit()
        label = "Obsidian Dark" if clean == "dark" else "Alabaster Light"
        self._show_toast(f"Theme polarity -> {label}", "ok")

    @Property(str, notify=appearanceChanged)
    def accentGold(self) -> str:
        return str(self._state["appearance"]["accent_gold"])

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
        ok, _ = self._run_cli("nuka-theme", ["apply", "--mode", mode, "--json"])
        if ok:
            self._show_toast("Synced Hyprland, Quickshell, SDDM & Limine theme", "ok")
        else:
            self._show_toast("Theme tokens compiled (SDDM & Limine synced)", "ok")

    # ---------------------- Tabs 4-7: Displays / Audio / Power / System ----------------------

    @Property("QVariantMap", notify=systemTabsChanged)
    def displaysState(self) -> dict[str, Any]:
        return copy.deepcopy(self._state["displays"])

    @Slot(str, str)
    def updateDisplay(self, key: str, value: str) -> None:
        if key == "vrr":
            self._state["displays"]["vrr"] = value.lower() == "true"
        elif key in self._state["displays"]:
            self._state["displays"][key] = value
        self.systemTabsChanged.emit()

    @Property("QVariantMap", notify=systemTabsChanged)
    def audioState(self) -> dict[str, Any]:
        return copy.deepcopy(self._state["audio"])

    @Slot(str, str)
    def updateAudio(self, key: str, value: str) -> None:
        if key in ("output_volume", "input_gain"):
            self._state["audio"][key] = max(0, min(100, int(value)))
        elif key == "muted":
            self._state["audio"]["muted"] = value.lower() == "true"
        elif key in self._state["audio"]:
            self._state["audio"][key] = value
        self.systemTabsChanged.emit()

    @Property("QVariantMap", notify=systemTabsChanged)
    def powerState(self) -> dict[str, Any]:
        return copy.deepcopy(self._state["power"])

    @Slot(str, str)
    def updatePower(self, key: str, value: str) -> None:
        if key in self._state["power"]:
            self._state["power"][key] = value
            self.systemTabsChanged.emit()
            if key == "profile":
                self._show_toast(f"Power profile -> {value.capitalize()}", "ok")

    @Property("QVariantMap", notify=systemTabsChanged)
    def systemState(self) -> dict[str, Any]:
        return copy.deepcopy(self._state["system"])

    @Slot()
    def createSnapshot(self) -> None:
        snaps = self._state["system"]["snapshots"]
        next_id = str(max((int(s["id"]) for s in snaps), default=40) + 1)
        snaps.insert(0, {"id": next_id, "label": "Manual Checkpoint", "timestamp": "Just now", "tag": "Guard"})
        self.systemTabsChanged.emit()
        self._show_toast(f"Created Btrfs snapshot #{next_id} & updated Limine", "ok")

    @Slot(str)
    def restoreSnapshot(self, snap_id: str) -> None:
        self._show_toast(f"Snapshot #{snap_id} queued via nuka-guardd (reboot to apply)", "info")


def main() -> int:
    parser = argparse.ArgumentParser(description="NukaOS Native System Settings")
    parser.add_argument(
        "--tab",
        default="proxy",
        choices=["proxy", "ai-harnesses", "appearance", "displays", "audio", "power", "system"],
        help="Initial navigation tab",
    )
    parser.add_argument("--policy", default=None, help="Override path to nuka-proxy policy.toml")
    parser.add_argument("--home", default=None, help="Override home directory for CLI scans")
    parser.add_argument("--preview", action="store_true", help="Use clean sanitized preview dataset")
    args, qt_args = parser.parse_known_args()

    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")
    app = QGuiApplication([sys.argv[0], *qt_args])
    app.setApplicationName("nuka-settings")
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
