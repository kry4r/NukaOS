#!/usr/bin/env python3
"""NukaOS Native OmniMail-Inspired Mail Client (Qt6 QML + PySide6).

Pure matte-obsidian 3-pane desktop mail workbench backed by the Rust `nuka-mail`
CLI engine (`crates/nuka-mail`) and local content-addressed `.eml` JSON store.
"""

from __future__ import annotations

import argparse
import atexit
from datetime import datetime
import email
import email.header
from email.message import EmailMessage
import email.parser
import email.policy
import email.utils
import base64
import hashlib
from http.server import BaseHTTPRequestHandler, HTTPServer
import imaplib
import json
import os
from pathlib import Path
import re
import secrets
import shutil
import smtplib
import ssl
import subprocess
import sys
import tempfile
import threading
from typing import Any
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET

from PySide6.QtCore import Property, QFileSystemWatcher, QObject, QTimer, QUrl, Signal, Slot
from PySide6.QtGui import QDesktopServices, QFont, QFontDatabase, QGuiApplication
from PySide6.QtQml import QQmlApplicationEngine

# Register RFC 2971 IMAP ID command (required by NetEase 163/126/Lingxi after LOGIN)
if "ID" not in imaplib.Commands:
    imaplib.Commands["ID"] = ("NONAUTH", "AUTH", "SELECTED")

_IMAP_RFC2971_ID_ARGS = '("name" "NukaMail" "version" "0.1.0" "vendor" "NukaOS")'
_RFC2971_PROVIDER_IDS = frozenset({"netease-163", "netease-126", "netease-lingxi"})
_DEFAULT_NET_TIMEOUT_SEC = 10.0
_DEFAULT_SYNC_LIMIT = 25

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parent.parent
ICONS_DIR = SCRIPT_DIR / "icons"
NUKA_CONFIG_DIR = Path.home() / ".config" / "nuka"

DARK_PALETTE: dict[str, str] = {
    "bgWindow": "#0E0E13",
    "bgToolbar": "#111116",
    "bgSidebar": "#111116",
    "bgList": "#13131A",
    "bgReading": "#0E0E13",
    "bgSurface": "#16161E",
    "bgSurfaceAlt": "#14141C",
    "bgSurfaceHover": "#1C1C26",
    "bgInput": "#0E0E13",
    "bgSelected": "#1B1A16",
    "bgSelectedNeutral": "#181822",
    "bgModal": "#121218",
    "bgOverlay": "#C4060609",
    "bgBadge": "#1B1B26",
    "bgBadgeCount": "#22222E",
    "bgAvatar": "#191923",
    "borderAvatar": "#2B2B38",
    "border": "#24242E",
    "borderHover": "#323240",
    "borderModal": "#2C2C3A",
    "divider": "#24242E",
    "subDivider": "#1D1D26",
    "gold": "#D4AF37",
    "goldEnd": "#E2C15A",
    "goldHoverStart": "#DFBC49",
    "goldHoverEnd": "#EDD174",
    "goldBright": "#E6C765",
    "goldText": "#E6C765",
    "goldFg": "#0E0E13",
    "goldTintBg": "#191813",
    "goldTintHover": "#241F13",
    "goldTintBorder": "#463D22",
    "selectionBg": "#4A3E18",
    "selectionFg": "#F2F2F4",
    "textPrimary": "#F2F2F4",
    "textBody": "#DCDCE6",
    "textSecondary": "#A4A4B6",
    "textMuted": "#747486",
    "textSelectedTime": "#A69E86",
    "textToolbar": "#C4C4D4",
    "statusOk": "#7FB88A",
    "statusOkBg": "#111E17",
    "statusOkBorder": "#244230",
    "statusWarn": "#E5B54F",
    "statusWarnBg": "#1F1B12",
    "statusWarnBorder": "#46391D",
    "statusDanger": "#E58787",
    "statusDangerBg": "#1C1214",
    "statusDangerBorder": "#4A2429",
    "statusDangerBody": "#D0A6AA",
    "dotInactive": "#545466",
    "toastBg": "#161620",
    "bulletDot": "#D0D0DC",
    "folderHover": "#171720",
    "rowHover": "#181822",
    "tileBg": "#16161F",
    "tileBorder": "#23232F",
}

LIGHT_PALETTE: dict[str, str] = {
    "bgWindow": "#FAFAFC",
    "bgToolbar": "#F3F3F7",
    "bgSidebar": "#F2F2F6",
    "bgList": "#F6F6FA",
    "bgReading": "#FAFAFC",
    "bgSurface": "#FFFFFF",
    "bgSurfaceAlt": "#F3F3F8",
    "bgSurfaceHover": "#E9E9F2",
    "bgInput": "#FFFFFF",
    "bgSelected": "#F4EFE1",
    "bgSelectedNeutral": "#EAEAF3",
    "bgModal": "#FAFAFC",
    "bgOverlay": "#7012121A",
    "bgBadge": "#EFEFF6",
    "bgBadgeCount": "#E2E2EC",
    "bgAvatar": "#F3EDE0",
    "borderAvatar": "#DCCB9B",
    "border": "#D6D6E2",
    "borderHover": "#B4B4C6",
    "borderModal": "#CCCEDB",
    "divider": "#DDDDE7",
    "subDivider": "#E8E8F0",
    "gold": "#9C7614",
    "goldEnd": "#B38B1D",
    "goldHoverStart": "#AA8118",
    "goldHoverEnd": "#C29824",
    "goldBright": "#8A6510",
    "goldText": "#8A6510",
    "goldFg": "#FFFFFF",
    "goldTintBg": "#F5EFE0",
    "goldTintHover": "#ECE2C7",
    "goldTintBorder": "#D6C082",
    "selectionBg": "#E9D9A4",
    "selectionFg": "#121216",
    "textPrimary": "#121216",
    "textBody": "#24242E",
    "textSecondary": "#4A4A5A",
    "textMuted": "#666678",
    "textSelectedTime": "#7A6222",
    "textToolbar": "#363644",
    "statusOk": "#256336",
    "statusOkBg": "#E7F4EC",
    "statusOkBorder": "#A9D5B7",
    "statusWarn": "#8A5E10",
    "statusWarnBg": "#FBF3E0",
    "statusWarnBorder": "#DFC584",
    "statusDanger": "#A83333",
    "statusDangerBg": "#FCECEC",
    "statusDangerBorder": "#E5B2B5",
    "statusDangerBody": "#7A2828",
    "dotInactive": "#9898AA",
    "toastBg": "#FFFFFF",
    "bulletDot": "#5A5A6C",
    "folderHover": "#EAEAF2",
    "rowHover": "#EFEFF6",
    "tileBg": "#FFFFFF",
    "tileBorder": "#D8D8E4",
}

TRANSLATIONS: dict[str, dict[str, str]] = {
    "en": {
        "app_title": "Mail",
        "sync": "Sync",
        "syncing": "Sync...",
        "compose": "Compose",
        "folder_inbox": "Inbox",
        "folder_starred": "Starred",
        "folder_sent": "Sent",
        "folder_drafts": "Drafts",
        "folder_archive": "Archive",
        "folder_trash": "Trash",
        "accounts": "ACCOUNTS",
        "unified_inbox": "Unified Inbox",
        "add_account": "Add Account",
        "import_eml": "Import .eml",
        "import_eml_title": "Import Local .eml Message",
        "search_placeholder": "Search local mail...",
        "unread": "Unread",
        "no_accounts_short": "No email accounts yet",
        "no_messages": "No messages",
        "no_accounts_title": "No Email Accounts Yet",
        "folder_empty": "Folder is Empty",
        "select_message": "Select a message to read",
        "add_email_account": "Add Email Account",
        "sync_inbox": "Sync Inbox",
        "reply": "Reply",
        "forward": "Forward",
        "archive": "Archive",
        "trash": "Trash",
        "privacy_ai": "Privacy AI",
        "to_prefix": "To: ",
        "remote_blocked": "Remote images blocked",
        "show_once": "Show once",
        "pg_blocked": "PrivacyGuard Blocked · Step 1 Sensitive Content",
        "pg_summary": "AI Summary (PrivacyGuard · Local)",
        "pg_verified": "5-Step Verified",
        "pg_redacted_suffix": "PII Redacted",
        "add_mail_account": "Add Mail",
        "presets_suffix": "Presets",
        "oauth_signin_btn": "Sign in with Browser",
        "tab_browser_signin": "Browser Sign-in",
        "tab_app_password": "App Password",
        "oauth_or_app_pwd": "Use app password",
        "use_browser_signin": "Use browser sign-in",
        "get_app_password": "Get App Password ↗",
        "app_password_label": "App Password",
        "password_label": "Password",
        "custom_tab": "Custom",
        "custom_title": "Custom Mail",
        "provider_qq": "QQ Mail",
        "provider_163": "NetEase 163",
        "advanced_server": "Server Settings",
        "discovering_domain": "Auto-discovering server…",
        "ispdb_detected": "Auto-discovered · ",
        "ready_tls": "TLS ready",
        "manual_server_hint": "Enter IMAP / SMTP server details",
        "cat_All": "All",
        "cat_Community": "Community",
        "cat_Global": "Global",
        "cat_China": "China",
        "cat_Enterprise": "Enterprise",
        "cat_Custom": "Custom",
        "email_address": "Email Address",
        "email_placeholder": "you@example.com",
        "auto_detected": "Auto-detected · ",
        "preset_prefix": "Preset · ",
        "display_name": "Display Name",
        "display_name_placeholder": "Optional",
        "password_placeholder": "Enter app password",
        "custom_password_placeholder": "Enter password",
        "imap_host": "IMAP Server",
        "smtp_host": "SMTP Server",
        "port": "Port",
        "local_cas_note": "",
        "cancel": "Cancel",
        "invalid_email": "Enter a valid email address",
        "compose_title": "Compose",
        "manual_send_badge": "Manual send only · AI never auto-sends",
        "from_label": "From",
        "to_label": "To",
        "subject_label": "Subject",
        "no_acct_drafts": "No account configured (drafts saved locally)",
        "discard": "Discard",
        "send": "Send",
        "save_draft": "Save Draft",
        "invalid_recipient": "Enter a valid recipient email address",
        "dmarc_pass": "SPF · DKIM · DMARC Pass",
        "dmarc_fail": "DMARC Verification Failed",
        "dmarc_unverified": "SPF · DKIM · Unverified",
        "moved_archive": "Moved to Archive",
        "moved_trash": "Moved to Trash",
        "remote_allowed_once": "Remote images allowed once for this message",
        "draft_saved": "Draft saved locally",
    },
    "zh": {
        "app_title": "邮件",
        "sync": "同步",
        "syncing": "同步中...",
        "compose": "写邮件",
        "folder_inbox": "收件箱",
        "folder_starred": "星标邮件",
        "folder_sent": "已发送",
        "folder_drafts": "草稿箱",
        "folder_archive": "归档",
        "folder_trash": "回收站",
        "accounts": "邮箱账户",
        "unified_inbox": "统一收件箱",
        "add_account": "添加账户",
        "import_eml": "导入 .eml",
        "import_eml_title": "导入本地 .eml 邮件",
        "search_placeholder": "搜索本地邮件...",
        "unread": "未读",
        "no_accounts_short": "暂无邮箱账户",
        "no_messages": "暂无邮件",
        "no_accounts_title": "暂无邮箱账户",
        "folder_empty": "当前文件夹为空",
        "select_message": "选择一封邮件查看",
        "add_email_account": "添加邮箱账户",
        "sync_inbox": "同步收件箱",
        "reply": "回复",
        "forward": "转发",
        "archive": "归档",
        "trash": "删除",
        "privacy_ai": "隐私 AI",
        "to_prefix": "收件人：",
        "remote_blocked": "已拦截远程图片",
        "show_once": "本次显示",
        "pg_blocked": "隐私保护已拦截 · 敏感内容",
        "pg_summary": "AI 摘要（隐私保护 · 本地）",
        "pg_verified": "五步安全校验",
        "pg_redacted_suffix": "处隐私已脱敏",
        "add_mail_account": "添加邮箱",
        "presets_suffix": "个预设",
        "oauth_signin_btn": "前往浏览器登录",
        "tab_browser_signin": "浏览器登录",
        "tab_app_password": "应用密码",
        "oauth_or_app_pwd": "使用应用密码",
        "use_browser_signin": "改用浏览器登录",
        "get_app_password": "获取授权码 ↗",
        "app_password_label": "应用专用密码",
        "password_label": "密码",
        "custom_tab": "自定义",
        "custom_title": "自定义邮箱",
        "provider_qq": "QQ 邮箱",
        "provider_163": "网易 163",
        "advanced_server": "服务器设置",
        "discovering_domain": "正在自动发现服务器…",
        "ispdb_detected": "自动发现 · ",
        "ready_tls": "TLS 已就绪",
        "manual_server_hint": "请填写 IMAP / SMTP 服务器信息",
        "cat_All": "全部",
        "cat_Community": "社区",
        "cat_Global": "国际",
        "cat_China": "国内",
        "cat_Enterprise": "企业",
        "cat_Custom": "自定义",
        "email_address": "邮箱地址",
        "email_placeholder": "you@example.com",
        "auto_detected": "自动识别 · ",
        "preset_prefix": "预设 · ",
        "display_name": "显示名称",
        "display_name_placeholder": "选填",
        "password_placeholder": "输入应用专用密码",
        "custom_password_placeholder": "输入密码",
        "imap_host": "IMAP 服务器",
        "smtp_host": "SMTP 服务器",
        "port": "端口",
        "local_cas_note": "",
        "cancel": "取消",
        "invalid_email": "请输入有效的邮箱地址",
        "compose_title": "撰写邮件",
        "manual_send_badge": "仅手动发送 · AI 永不自动发信",
        "from_label": "发件人",
        "to_label": "收件人",
        "subject_label": "主题",
        "no_acct_drafts": "尚未配置账户（草稿仅存本地）",
        "discard": "放弃",
        "send": "发送",
        "save_draft": "保存草稿",
        "invalid_recipient": "请输入有效的收件人邮箱",
        "dmarc_pass": "SPF · DKIM · DMARC 通过",
        "dmarc_fail": "DMARC 校验失败",
        "dmarc_unverified": "SPF · DKIM · 未验证",
        "moved_archive": "已归档",
        "moved_trash": "已移至回收站",
        "remote_allowed_once": "已允许本次加载此邮件的远程图片",
        "draft_saved": "草稿已保存到本地",
    },
}

_HEX_COLOR_RE = re.compile(r"#([0-9a-fA-F]{6})\b")
_DARK_ON_GOLD_ICONS = frozenset({"plus-dark", "refresh-dark"})


def _recolor_svg_for_light(name: str, svg_text: str) -> str:
    if name in _DARK_ON_GOLD_ICONS:
        return re.sub(r"#0[eE]0[eE]13|#111116", "#FFFFFF", svg_text)

    exact = {
        "#d4af37": "#B38B1D" if name == "nuka-logo" else "#9C7614",
        "#cfa93b": "#8C6810",
        "#7fb88a": "#256336",
        "#66cc8a": "#256336",
        "#d96b6b": "#A83333",
        "#e5b54f": "#8A5E10",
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
            if name == "nuka-logo" and lum >= 0.70:
                return "#18181E"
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

# Exact 1:1 mirror of `crates/nuka-mail/src/providers.rs` (18 built-in presets)
_FALLBACK_PRESETS: list[dict[str, Any]] = [
    {
        "id": "linux-do",
        "label": "Linux.do Community Mail",
        "category": "Community",
        "domains": ["linux.do"],
        "imap_host": "mail.linux.do",
        "imap_port": 993,
        "smtp_host": "mail.linux.do",
        "smtp_port": 465,
        "auth": "imap-password",
        "requires_rfc2971_id": False,
        "legacy_charset": None,
    },
    {
        "id": "gmail",
        "label": "Gmail",
        "category": "Global",
        "domains": ["gmail.com", "googlemail.com"],
        "imap_host": "imap.gmail.com",
        "imap_port": 993,
        "smtp_host": "smtp.gmail.com",
        "smtp_port": 465,
        "auth": "o-auth2-pkce",
        "requires_rfc2971_id": False,
        "legacy_charset": None,
    },
    {
        "id": "outlook",
        "label": "Outlook / Hotmail",
        "category": "Global",
        "domains": ["outlook.com", "hotmail.com", "live.com", "msn.com"],
        "imap_host": "outlook.office365.com",
        "imap_port": 993,
        "smtp_host": "smtp.office365.com",
        "smtp_port": 587,
        "auth": "o-auth2-pkce",
        "requires_rfc2971_id": False,
        "legacy_charset": None,
    },
    {
        "id": "icloud",
        "label": "iCloud Mail",
        "category": "Global",
        "domains": ["icloud.com", "me.com", "mac.com"],
        "imap_host": "imap.mail.me.com",
        "imap_port": 993,
        "smtp_host": "smtp.mail.me.com",
        "smtp_port": 587,
        "auth": "app-password",
        "requires_rfc2971_id": False,
        "legacy_charset": None,
    },
    {
        "id": "qq",
        "label": "QQ / Foxmail",
        "category": "China",
        "domains": ["qq.com", "foxmail.com"],
        "imap_host": "imap.qq.com",
        "imap_port": 993,
        "smtp_host": "smtp.qq.com",
        "smtp_port": 465,
        "auth": "app-password",
        "requires_rfc2971_id": False,
        "legacy_charset": "GB18030",
    },
    {
        "id": "netease-163",
        "label": "NetEase 163",
        "category": "China",
        "domains": ["163.com"],
        "imap_host": "imap.163.com",
        "imap_port": 993,
        "smtp_host": "smtp.163.com",
        "smtp_port": 465,
        "auth": "app-password",
        "requires_rfc2971_id": True,
        "legacy_charset": "GB18030",
    },
    {
        "id": "netease-126",
        "label": "NetEase 126",
        "category": "China",
        "domains": ["126.com", "yeah.net"],
        "imap_host": "imap.126.com",
        "imap_port": 993,
        "smtp_host": "smtp.126.com",
        "smtp_port": 465,
        "auth": "app-password",
        "requires_rfc2971_id": True,
        "legacy_charset": "GB18030",
    },
    {
        "id": "yahoo",
        "label": "Yahoo Mail",
        "category": "Global",
        "domains": ["yahoo.com", "ymail.com"],
        "imap_host": "imap.mail.yahoo.com",
        "imap_port": 993,
        "smtp_host": "smtp.mail.yahoo.com",
        "smtp_port": 465,
        "auth": "app-password",
        "requires_rfc2971_id": False,
        "legacy_charset": None,
    },
    {
        "id": "yandex",
        "label": "Yandex Mail",
        "category": "Global",
        "domains": ["yandex.com", "yandex.ru"],
        "imap_host": "imap.yandex.com",
        "imap_port": 993,
        "smtp_host": "smtp.yandex.com",
        "smtp_port": 465,
        "auth": "app-password",
        "requires_rfc2971_id": False,
        "legacy_charset": None,
    },
    {
        "id": "naver",
        "label": "Naver Mail",
        "category": "Regional",
        "domains": ["naver.com"],
        "imap_host": "imap.naver.com",
        "imap_port": 993,
        "smtp_host": "smtp.naver.com",
        "smtp_port": 465,
        "auth": "app-password",
        "requires_rfc2971_id": False,
        "legacy_charset": "EUC-KR",
    },
    {
        "id": "fastmail",
        "label": "Fastmail",
        "category": "Global",
        "domains": ["fastmail.com", "fastmail.fm"],
        "imap_host": "imap.fastmail.com",
        "imap_port": 993,
        "smtp_host": "smtp.fastmail.com",
        "smtp_port": 465,
        "auth": "app-password",
        "requires_rfc2971_id": False,
        "legacy_charset": None,
    },
    {
        "id": "tencent-exmail",
        "label": "Tencent Exmail (企业邮)",
        "category": "Enterprise",
        "domains": ["exmail.qq.com"],
        "imap_host": "imap.exmail.qq.com",
        "imap_port": 993,
        "smtp_host": "smtp.exmail.qq.com",
        "smtp_port": 465,
        "auth": "app-password",
        "requires_rfc2971_id": False,
        "legacy_charset": "GB18030",
    },
    {
        "id": "aliyun-enterprise",
        "label": "Alibaba Mail (阿里企业邮)",
        "category": "Enterprise",
        "domains": ["aliyun.com"],
        "imap_host": "imap.qiye.aliyun.com",
        "imap_port": 993,
        "smtp_host": "smtp.qiye.aliyun.com",
        "smtp_port": 465,
        "auth": "imap-password",
        "requires_rfc2971_id": False,
        "legacy_charset": "GB18030",
    },
    {
        "id": "netease-lingxi",
        "label": "NetEase Enterprise (灵犀企业邮)",
        "category": "Enterprise",
        "domains": ["qiye.163.com"],
        "imap_host": "imaphz.qiye.163.com",
        "imap_port": 993,
        "smtp_host": "smtphz.qiye.163.com",
        "smtp_port": 465,
        "auth": "app-password",
        "requires_rfc2971_id": True,
        "legacy_charset": "GB18030",
    },
    {
        "id": "feishu",
        "label": "Feishu Mail (飞书邮箱)",
        "category": "Enterprise",
        "domains": ["feishu.cn", "larksuite.com"],
        "imap_host": "imap.feishu.cn",
        "imap_port": 993,
        "smtp_host": "smtp.feishu.cn",
        "smtp_port": 465,
        "auth": "app-password",
        "requires_rfc2971_id": False,
        "legacy_charset": None,
    },
    {
        "id": "263-mail",
        "label": "263 Enterprise Mail",
        "category": "Enterprise",
        "domains": ["263.net"],
        "imap_host": "imap.263.net",
        "imap_port": 993,
        "smtp_host": "smtp.263.net",
        "smtp_port": 465,
        "auth": "imap-password",
        "requires_rfc2971_id": False,
        "legacy_charset": "GB18030",
    },
    {
        "id": "zoho",
        "label": "Zoho Workplace",
        "category": "Enterprise",
        "domains": ["zoho.com", "zohomail.com"],
        "imap_host": "imappro.zoho.com",
        "imap_port": 993,
        "smtp_host": "smtppro.zoho.com",
        "smtp_port": 465,
        "auth": "app-password",
        "requires_rfc2971_id": False,
        "legacy_charset": None,
    },
    {
        "id": "generic-imap",
        "label": "Custom IMAP / SMTP (Mailcow / Stalwart)",
        "category": "Custom",
        "domains": [],
        "imap_host": "",
        "imap_port": 993,
        "smtp_host": "",
        "smtp_port": 465,
        "auth": "imap-password",
        "requires_rfc2971_id": False,
        "legacy_charset": None,
    },
]

# Short compact tile titles for the 18-preset grid
_SHORT_LABELS: dict[str, str] = {
    "linux-do": "Linux.do Mail",
    "gmail": "Gmail",
    "outlook": "Outlook / Hotmail",
    "icloud": "iCloud Mail",
    "qq": "QQ / Foxmail",
    "netease-163": "NetEase 163",
    "netease-126": "NetEase 126",
    "yahoo": "Yahoo Mail",
    "yandex": "Yandex Mail",
    "naver": "Naver Mail",
    "fastmail": "Fastmail",
    "tencent-exmail": "Tencent Exmail",
    "aliyun-enterprise": "Alibaba Enterprise",
    "netease-lingxi": "NetEase Lingxi",
    "feishu": "Feishu Mail",
    "263-mail": "263 Enterprise",
    "zoho": "Zoho Workplace",
    "generic-imap": "Custom IMAP",
}

# Exact 1:1 mirror of `crates/nuka-mail/src/security.rs`
_SENSITIVE_KEYWORDS: tuple[str, ...] = (
    "verification code",
    "security code",
    "one-time password",
    "otp",
    "2fa",
    "验证码",
    "动态码",
    "安全码",
    "登录确认",
    "银行账单",
    "信用卡账单",
    "bank statement",
    "wire transfer",
    "password reset",
    "重置密码",
)


def _auth_label(auth_raw: str) -> str:
    norm = (auth_raw or "").lower()
    if norm in ("o-auth2-pkce", "oauth2-pkce"):
        return "OAuth2 PKCE"
    if norm == "app-password":
        return "App Password"
    return "IMAP Password"


def _auth_short(auth_raw: str) -> str:
    norm = (auth_raw or "").lower()
    if norm in ("o-auth2-pkce", "oauth2-pkce"):
        return "OAuth2"
    if norm == "app-password":
        return "App Pass"
    return "IMAP TLS"


def _resolve_backend_cmd() -> list[str] | None:
    found = shutil.which("nuka-mail")
    if found:
        return [found]
    repo_root = SCRIPT_DIR.parent.parent
    exe = "nuka-mail.exe" if os.name == "nt" else "nuka-mail"
    for profile in ("release", "debug"):
        cand = repo_root / "target" / profile / exe
        if cand.exists():
            return [str(cand)]
    return None


def _resolve_fonts() -> tuple[str, str]:
    if os.name == "nt":
        win_fonts = Path(os.environ.get("WINDIR", r"C:\Windows")) / "Fonts"
        for ttf in (
            "segoeui.ttf",
            "segoeuib.ttf",
            "seguisb.ttf",
            "consola.ttf",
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


def _sanitize_html_body(raw_html: str, allow_remote_images: bool) -> dict[str, Any]:
    """1:1 mirror of `crates/nuka-mail/src/security.rs::sanitize_html_body`."""
    stripped_scripts = 0
    out_parts: list[str] = []
    rest = raw_html
    while True:
        low = rest.lower()
        start = low.find("<script")
        if start == -1:
            break
        out_parts.append(rest[:start])
        after = rest[start:]
        end = after.lower().find("</script>")
        stripped_scripts += 1
        if end != -1:
            rest = after[end + 9 :]
        else:
            rest = ""
            break
    out_parts.append(rest)
    cleaned = "".join(out_parts).replace("javascript:", "blocked:")

    blocked_remote_images = 0
    if allow_remote_images:
        final_html = cleaned
    else:
        rewritten: list[str] = []
        cursor = cleaned
        while True:
            pos = cursor.lower().find('src="http')
            if pos == -1:
                break
            rewritten.append(cursor[:pos])
            rewritten.append('data-blocked-src="http')
            cursor = cursor[pos + 9 :]
            blocked_remote_images += 1
        rewritten.append(cursor)
        final_html = "".join(rewritten)

    return {
        "html": final_html,
        "blocked_remote_images": blocked_remote_images,
        "stripped_scripts": stripped_scripts,
    }


def _redact_pii_python(text: str) -> tuple[str, int]:
    """1:1 mirror of `crates/nuka-mail/src/security.rs::redact_pii`."""
    redactions = 0
    tokens: list[str] = []
    for word in text.split():
        clean = re.sub(r"^[^A-Za-z0-9_-]+|[^A-Za-z0-9_-]+$", "", word)
        is_secret = (
            clean.startswith("sk-")
            or clean.startswith("ghp_")
            or clean.startswith("AIza")
            or clean.startswith("eyJ")
        )
        is_cn_phone = len(clean) == 11 and clean.startswith("1") and clean.isdigit()
        is_id_or_card = (
            (len(clean) == 18 or 16 <= len(clean) <= 19)
            and len(clean) > 1
            and clean[:-1].isdigit()
        )
        if is_secret:
            redactions += 1
            tokens.append("[REDACTED_SECRET]")
        elif is_cn_phone:
            redactions += 1
            tokens.append("[REDACTED_PHONE]")
        elif is_id_or_card:
            redactions += 1
            tokens.append("[REDACTED_ID]")
        else:
            tokens.append(word)
    return " ".join(tokens), redactions


def _check_privacy_guard_python(
    subject: str,
    plain_body: str,
    include_subject: bool = True,
    user_triggered: bool = True,
) -> dict[str, Any]:
    """1:1 fallback mirror of `crates/nuka-mail/src/security.rs::check_privacy_guard`."""
    if not user_triggered:
        return {
            "status": "blocked",
            "reason": "Background AI inspection is disabled by PrivacyGuard (step 4)",
        }
    combined = f"{subject}\n{plain_body}".lower()
    for kw in _SENSITIVE_KEYWORDS:
        if kw.lower() in combined:
            return {
                "status": "blocked",
                "reason": f"Sensitive email category blocked by PrivacyGuard: '{kw}'",
            }
    redacted_body, count = _redact_pii_python(plain_body)
    redacted_subject = None
    if include_subject:
        redacted_subject, c2 = _redact_pii_python(subject)
        count += c2
    return {
        "status": "allowed",
        "redacted_subject": redacted_subject,
        "redacted_body": redacted_body,
        "redactions_applied": count,
    }


def _extract_initials(name: str, email: str) -> str:
    clean = (name or "").strip()
    parts = [p for p in re.split(r"[\s._-]+", clean) if p]
    if len(parts) >= 2:
        return (parts[0][0] + parts[1][0]).upper()
    if len(parts) == 1 and len(parts[0]) >= 2:
        return parts[0][:2].upper()
    local = (email.split("@")[0] if "@" in email else email).strip()
    return (local[:2] or "NM").upper()


def _parse_from_field(raw_from: str) -> tuple[str, str]:
    raw = (raw_from or "").strip()
    m = re.match(r"^(.*)<([^>]+)>$", raw)
    if m:
        name = m.group(1).strip().strip('"')
        email = m.group(2).strip()
        return (name or email), email
    if "@" in raw:
        domain = raw.split("@", 1)[1].split(".", 1)[0].capitalize()
        return domain, raw
    return raw or "Unknown", raw


def _format_dmarc_badge(dmarc: dict[str, Any], is_zh: bool = False) -> str:
    spf = str(dmarc.get("spf", "none")).lower()
    dkim = str(dmarc.get("dkim", "none")).lower()
    dm = str(dmarc.get("dmarc", "none")).lower()
    t = TRANSLATIONS["zh" if is_zh else "en"]
    if dmarc.get("trusted"):
        return t["dmarc_pass"]
    if spf == "fail" or dkim == "fail" or dm == "fail":
        return t["dmarc_fail"]
    return t["dmarc_unverified"]


def _parse_dmarc_header_python(header_value: str) -> dict[str, Any]:
    """1:1 fallback mirror of `crates/nuka-mail/src/security.rs::parse_dmarc_header`."""
    lower = (header_value or "").lower()

    def _extract(key: str) -> str:
        token = f"{key}="
        idx = lower.find(token)
        if idx == -1:
            return "none"
        tail = lower[idx + len(token) :]
        val = re.split(r"[\s;]+", tail, maxsplit=1)[0].strip()
        return val or "none"

    spf = _extract("spf")
    dkim = _extract("dkim")
    dmarc = _extract("dmarc")
    trusted = dmarc == "pass" or (spf == "pass" and dkim == "pass")
    return {"spf": spf, "dkim": dkim, "dmarc": dmarc, "trusted": trusted}


def _decode_bytes_with_fallback(
    raw: bytes,
    declared_charset: str | None = None,
    legacy_charset: str = "",
) -> str:
    candidates: list[str] = []
    for cs in (declared_charset, "utf-8", legacy_charset, "gb18030", "euc-kr", "latin-1"):
        if cs:
            norm = cs.strip().strip('"').strip("'").lower()
            if norm in ("gb2312", "gbk", "cp936", "x-gbk"):
                norm = "gb18030"
            if norm and norm not in candidates:
                candidates.append(norm)
    for cs in candidates:
        try:
            return raw.decode(cs)
        except (LookupError, UnicodeDecodeError):
            continue
    return raw.decode("utf-8", errors="replace")


def _decode_mime_header(value: str | None, legacy_charset: str = "gb18030") -> str:
    if not value:
        return ""
    try:
        parts = email.header.decode_header(str(value))
    except Exception:  # noqa: BLE001
        return str(value).strip()
    out: list[str] = []
    for chunk, charset in parts:
        if isinstance(chunk, bytes):
            out.append(_decode_bytes_with_fallback(chunk, charset, legacy_charset))
        else:
            out.append(str(chunk))
    return re.sub(r"\s+", " ", "".join(out)).strip()


def _format_size(num_bytes: int) -> str:
    if num_bytes >= 1024 * 1024:
        return f"{num_bytes / (1024 * 1024):.1f} MB"
    if num_bytes >= 1024:
        return f"{max(1, round(num_bytes / 1024))} KB"
    return f"{num_bytes} B"


def _format_email_dates(date_header: str) -> tuple[str, str]:
    raw = (date_header or "").strip()
    if not raw:
        return "Now", "Local CAS"
    dt: datetime | None = None
    try:
        dt = email.utils.parsedate_to_datetime(raw)
    except (TypeError, ValueError, IndexError):
        dt = None
    if dt is None:
        try:
            dt = datetime.fromisoformat(raw.replace("Z", "+00:00"))
        except ValueError:
            dt = None
    if dt is None:
        short = raw[:12].strip() or "Now"
        return short, raw

    now = datetime.now(dt.tzinfo) if dt.tzinfo is not None else datetime.now()
    if dt.date() == now.date():
        time_short = dt.strftime("%H:%M")
    else:
        time_short = f"{dt.strftime('%b')} {dt.day}"
    date_full = f"{dt.strftime('%b')} {dt.day}, {dt.year} · {dt.strftime('%H:%M')}"
    return time_short, date_full


def _strip_html_tags(html_text: str) -> str:
    cleaned = re.sub(r"(?is)<(script|style).*?>.*?</\1>", "", html_text or "")
    cleaned = re.sub(r"(?i)<br\s*/?>", "\n", cleaned)
    cleaned = re.sub(r"(?i)</(p|div|li|tr|h[1-6])>", "\n\n", cleaned)
    cleaned = re.sub(r"<[^>]+>", "", cleaned)
    cleaned = re.sub(r"\n{3,}", "\n\n", cleaned)
    return cleaned.strip()


def _parse_raw_eml(raw_bytes: bytes, legacy_charset: str = "") -> dict[str, Any]:
    """Parse raw RFC-5322 / MIME `.eml` bytes with GB18030/legacy charset & DMARC support."""
    msg = email.parser.BytesParser(policy=email.policy.compat32).parsebytes(raw_bytes)
    subject = _decode_mime_header(msg.get("Subject"), legacy_charset or "gb18030") or "(No Subject)"
    from_raw = _decode_mime_header(msg.get("From"), legacy_charset or "gb18030")
    to_raw = _decode_mime_header(msg.get("To"), legacy_charset or "gb18030")
    to_list = [addr.strip() for addr in to_raw.split(",") if addr.strip()]
    date_iso = str(msg.get("Date") or "").strip()

    auth_headers = msg.get_all("Authentication-Results") or []
    auth_combined = " ; ".join(re.sub(r"\s+", " ", str(h)) for h in auth_headers)
    dmarc = _parse_dmarc_header_python(auth_combined)

    plain_parts: list[str] = []
    html_parts: list[str] = []
    attachments: list[dict[str, str]] = []

    if msg.is_multipart():
        for part in msg.walk():
            if part.is_multipart():
                continue
            ctype = (part.get_content_type() or "text/plain").lower()
            disp = str(part.get("Content-Disposition") or "").lower()
            filename_raw = part.get_filename()
            payload = part.get_payload(decode=True)
            if payload is None:
                raw_p = part.get_payload()
                payload = raw_p.encode("utf-8", errors="replace") if isinstance(raw_p, str) else b""

            if "attachment" in disp or filename_raw:
                fname = _decode_mime_header(filename_raw, legacy_charset or "gb18030") or "attachment.bin"
                attachments.append({"name": fname, "size": _format_size(len(payload))})
                continue

            if ctype == "text/plain":
                plain_parts.append(
                    _decode_bytes_with_fallback(payload, part.get_content_charset(), legacy_charset)
                )
            elif ctype == "text/html":
                html_parts.append(
                    _decode_bytes_with_fallback(payload, part.get_content_charset(), legacy_charset)
                )
    else:
        ctype = (msg.get_content_type() or "text/plain").lower()
        payload = msg.get_payload(decode=True)
        if payload is None:
            raw_p = msg.get_payload()
            payload = raw_p.encode("utf-8", errors="replace") if isinstance(raw_p, str) else b""
        decoded = _decode_bytes_with_fallback(payload, msg.get_content_charset(), legacy_charset)
        if ctype == "text/html":
            html_parts.append(decoded)
        else:
            plain_parts.append(decoded)

    body_html = "\n".join(h.strip() for h in html_parts if h.strip()) or None
    body_plain = "\n\n".join(p.strip() for p in plain_parts if p.strip())
    if not body_plain and body_html:
        body_plain = _strip_html_tags(body_html)

    snippet = re.sub(r"\s+", " ", body_plain).strip()[:140]
    return {
        "from": from_raw,
        "to": to_list,
        "subject": subject,
        "date_iso": date_iso,
        "snippet": snippet,
        "body_plain": body_plain,
        "body_html": body_html,
        "dmarc": dmarc,
        "attachments": attachments,
    }


def _atomic_write_json(path: Path, payload: dict[str, Any], mode: int | None = None) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    if mode is not None and os.name == "posix":
        try:
            os.chmod(path.parent, 0o700)
        except OSError:
            pass
    raw_bytes = json.dumps(payload, indent=2, ensure_ascii=False).encode("utf-8") + b"\n"
    fd, tmp_name = tempfile.mkstemp(prefix=f".{path.name}.", suffix=".tmp", dir=str(path.parent))
    tmp_path = Path(tmp_name)
    try:
        if mode is not None and os.name == "posix":
            os.fchmod(fd, mode)
        with os.fdopen(fd, "wb") as handle:
            handle.write(raw_bytes)
            handle.flush()
            os.fsync(handle.fileno())
        if mode is not None and os.name == "posix":
            os.chmod(tmp_path, mode)
        os.replace(tmp_path, path)
        if mode is not None and os.name == "posix":
            os.chmod(path, mode)
    except Exception:
        try:
            tmp_path.unlink(missing_ok=True)
        except OSError:
            pass
        raise


class _CredentialStore:
    """Secure local per-account credential store (`~/.config/nuka/mail/credentials.json`, 0600 on POSIX)."""

    def __init__(self, path: Path | None = None, readonly: bool = False) -> None:
        env_path = os.environ.get("NUKA_MAIL_CREDENTIALS_PATH", "").strip()
        if path is not None:
            self.path = path
        elif env_path:
            self.path = Path(env_path)
        else:
            self.path = Path.home() / ".config" / "nuka" / "mail" / "credentials.json"
        self.readonly = readonly

    def load_all(self) -> dict[str, dict[str, Any]]:
        if self.readonly or not self.path.exists():
            return {}
        try:
            data = json.loads(self.path.read_text(encoding="utf-8"))
            accounts = data.get("accounts")
            if isinstance(accounts, dict):
                return {str(k).lower(): dict(v) for k, v in accounts.items() if isinstance(v, dict)}
        except (OSError, json.JSONDecodeError):
            return {}
        return {}

    def get(self, account_id: str) -> dict[str, Any] | None:
        key = (account_id or "").strip().lower()
        if not key:
            return None
        return self.load_all().get(key)

    def has_password(self, account_id: str) -> bool:
        entry = self.get(account_id)
        return bool(entry and str(entry.get("password") or "").strip())

    def save(
        self,
        account_id: str,
        password: str,
        username: str = "",
        imap_host: str = "",
        imap_port: int = 993,
        smtp_host: str = "",
        smtp_port: int = 465,
    ) -> None:
        if self.readonly:
            return
        key = (account_id or "").strip().lower()
        if not key or not password:
            return
        accounts = self.load_all()
        accounts[key] = {
            "username": (username or account_id).strip(),
            "password": password,
            "imap_host": imap_host.strip(),
            "imap_port": int(imap_port or 993),
            "smtp_host": smtp_host.strip(),
            "smtp_port": int(smtp_port or 465),
        }
        _atomic_write_json(self.path, {"version": 1, "accounts": accounts}, mode=0o600)


def _imap_fetch_account_messages(
    acct: dict[str, Any],
    cred: dict[str, Any],
    limit: int = _DEFAULT_SYNC_LIMIT,
    timeout: float = _DEFAULT_NET_TIMEOUT_SEC,
) -> list[bytes]:
    """Fetch latest INBOX messages over IMAP4_SSL, sending RFC 2971 ID for NetEase providers."""
    imap_host = str(acct.get("imap_host") or cred.get("imap_host") or "").strip()
    imap_port = int(acct.get("imap_port") or cred.get("imap_port") or 993)
    username = str(cred.get("username") or acct.get("email") or "").strip()
    password = str(cred.get("password") or "")
    if not imap_host:
        raise ValueError(f"IMAP host not configured for {acct.get('email', '')}")
    if not password:
        raise ValueError(f"No IMAP password saved for {acct.get('email', '')}")

    requires_id = bool(acct.get("requires_rfc2971_id")) or (
        str(acct.get("provider_id") or "").lower() in _RFC2971_PROVIDER_IDS
    )
    ssl_ctx = ssl.create_default_context()
    conn = imaplib.IMAP4_SSL(host=imap_host, port=imap_port, ssl_context=ssl_ctx, timeout=timeout)
    raw_messages: list[bytes] = []
    try:
        typ, _ = conn.login(username, password)
        if typ != "OK":
            raise imaplib.IMAP4.error(f"IMAP LOGIN returned {typ}")

        if requires_id:
            id_typ, id_data = conn._simple_command("ID", _IMAP_RFC2971_ID_ARGS)
            conn._untagged_response(id_typ, id_data, "ID")

        sel_typ, _ = conn.select("INBOX", readonly=True)
        if sel_typ != "OK":
            raise imaplib.IMAP4.error(f"IMAP SELECT INBOX returned {sel_typ}")

        use_uid = True
        search_typ, search_data = conn.uid("SEARCH", None, "ALL")
        if search_typ != "OK" or not search_data or not search_data[0]:
            use_uid = False
            search_typ, search_data = conn.search(None, "ALL")

        if search_typ != "OK" or not search_data or not search_data[0]:
            return []

        raw_ids = search_data[0].split()
        target_ids = raw_ids[-max(1, limit) :]
        for msg_num in target_ids:
            if use_uid:
                fetch_typ, fetch_data = conn.uid("FETCH", msg_num, "(RFC822)")
            else:
                fetch_typ, fetch_data = conn.fetch(msg_num, "(RFC822)")
            if fetch_typ != "OK" or not fetch_data:
                continue
            for item in fetch_data:
                if isinstance(item, tuple) and len(item) >= 2 and isinstance(item[1], (bytes, bytearray)):
                    raw_messages.append(bytes(item[1]))
                    break
    finally:
        try:
            conn.logout()
        except Exception:  # noqa: BLE001
            pass

    return raw_messages


def _seed_accounts() -> list[dict[str, Any]]:
    return [
        {
            "id": "uka@linux.do",
            "email": "uka@linux.do",
            "display_name": "Linux.do",
            "provider_id": "linux-do",
            "imap_host": "mail.linux.do",
            "imap_port": 993,
            "smtp_host": "mail.linux.do",
            "smtp_port": 465,
            "requires_rfc2971_id": False,
        },
        {
            "id": "dev@163.com",
            "email": "dev@163.com",
            "display_name": "NetEase 163",
            "provider_id": "netease-163",
            "imap_host": "imap.163.com",
            "imap_port": 993,
            "smtp_host": "smtp.163.com",
            "smtp_port": 465,
            "requires_rfc2971_id": True,
        },
    ]


def _seed_messages() -> list[dict[str, Any]]:
    return [
        {
            "id": "msg-arch-review",
            "thread_id": "thr-arch-review",
            "account_id": "uka@linux.do",
            "folder": "inbox",
            "from_name": "Linux.do",
            "from_email": "uka@linux.do",
            "to": ["kry4r@nukaos.dev"],
            "subject": "NukaOS v0.1 Architecture Review",
            "time_short": "13:14",
            "date_full": "Dec 18, 2026 · 13:14",
            "snippet": "Native rendering pipeline, local CAS mail indexing, Arch ISO packaging",
            "body_plain": (
                "Hi Team,\n\n"
                "Following our initial tests on NukaOS v0.1, here is the architecture review "
                "for the local-first Rust mail engine:\n\n"
                "• Native Rendering Pipeline: Pure matte-obsidian workstation UI with crisp "
                "HiDPI typography and software-rasterizer safe layout.\n"
                "• Local CAS & FTS5 Mail Indexing: Content-addressed raw .eml storage with "
                "instant offline full-text search across 100k+ messages.\n"
                "• Arch ISO Packaging: Current ISO build #50224209408 incorporates base "
                "dynamic hardware planning and native Rust CLI suites.\n"
                "• Sync Protocol: Offline-first IMAP IDLE sync with RFC 2971 ID support "
                "for NetEase 163/126 and GB18030 charset decoding.\n\n"
                "Let's discuss during our sync at 14:00.\n\n"
                "Best,\nKry"
            ),
            "body_paragraphs": [
                {"kind": "text", "text": "Hi Team,"},
                {
                    "kind": "text",
                    "text": (
                        "Following our initial tests on NukaOS v0.1, here is the architecture "
                        "review for the local-first Rust mail engine:"
                    ),
                },
                {
                    "kind": "bullet",
                    "lead": "Native Rendering Pipeline:",
                    "text": "Pure matte-obsidian UI with crisp HiDPI typography and zero-blur layout.",
                },
                {
                    "kind": "bullet",
                    "lead": "Local CAS & FTS5 Indexing:",
                    "text": "Content-addressed .eml storage with sub-millisecond offline search across 100k+ mails.",
                },
                {
                    "kind": "bullet",
                    "lead": "Arch ISO Packaging:",
                    "text": "ISO build #50224209408 integrates orthogonal hardware planning and native Rust CLIs.",
                },
                {
                    "kind": "bullet",
                    "lead": "Sync Protocol:",
                    "text": "Offline-first IMAP IDLE with RFC 2971 ID handshake for NetEase 163/126 and GB18030.",
                },
                {"kind": "text", "text": "Let's discuss during our sync at 14:00.\n\nBest,\nKry"},
            ],
            "body_html": (
                '<p>NukaOS v0.1 Architecture Review</p>'
                '<img src="https://metrics.linux.do/open-pixel.gif" width="1" height="1">'
                '<img src="https://cdn.linux.do/banners/nuka-review.png" width="600">'
            ),
            "unread": True,
            "starred": False,
            "cas_sha256": "e3b0c44298fc1c149afbf4c8996fb924",
            "dmarc": {"spf": "pass", "dkim": "pass", "dmarc": "pass", "trusted": True},
            "attachments": [
                {"name": "nuka-mail-architecture-v1.pdf", "size": "420 KB"},
                {"name": "dmarc-audit.json", "size": "18 KB"},
            ],
            "summary_hints": [
                "Architectural review of NukaOS v0.1, focusing on matte-obsidian native UI and local CAS + FTS5 mail indexing.",
                "Confirms Arch ISO build #50224209408 packaging, RFC 2971 NetEase IMAP handshake, and offline-first sync protocol.",
            ],
        },
        {
            "id": "msg-gh-iso",
            "thread_id": "thr-gh-iso",
            "account_id": "uka@linux.do",
            "folder": "inbox",
            "from_name": "GitHub",
            "from_email": "notifications@github.com",
            "to": ["uka@linux.do"],
            "subject": "[kry4r/NukaOS] ISO Build #50224209408",
            "time_short": "12:40",
            "date_full": "Dec 18, 2026 · 12:40",
            "snippet": "Workflow build-archiso passed in 6m 42s · sha256 manifest signed",
            "body_plain": (
                "Run #50224209408 on branch main completed with status: SUCCESS.\n\n"
                "• Artifact: nukaos-2026.12-x86_64.iso (1.42 GiB)\n"
                "• Rust workspace clippy & tests: 118 passed, 0 warnings\n"
                "• On-call release contact: 13800138000\n"
                "• CI upload token fingerprint: ghp_nuka982341demo001\n\n"
                "Download signed checksums from the release pipeline."
            ),
            "body_html": '<p>ISO Build</p><img src="https://github.com/pixel/ci-502242.png">',
            "unread": True,
            "starred": False,
            "cas_sha256": "9f86d081884c7d659a2feaa0c55ad015",
            "dmarc": {"spf": "pass", "dkim": "pass", "dmarc": "pass", "trusted": True},
            "attachments": [{"name": "SHA256SUMS.asc", "size": "4 KB"}],
        },
        {
            "id": "msg-cf-r2",
            "thread_id": "thr-cf-r2",
            "account_id": "dev@163.com",
            "folder": "inbox",
            "from_name": "Cloudflare",
            "from_email": "noreply@notify.cloudflare.com",
            "to": ["dev@163.com"],
            "subject": "R2 Bucket repo.nukaos.dev Active",
            "time_short": "11:20",
            "date_full": "Dec 18, 2026 · 11:20",
            "snippet": "Custom domain TLS 1.3 certificate provisioned for pacman mirror",
            "body_plain": (
                "Your R2 bucket repo.nukaos.dev is now active across all edge regions.\n\n"
                "• Custom Domain: https://repo.nukaos.dev\n"
                "• TLS Mode: Full (Strict) · TLS 1.3 enabled\n"
                "• Egress: Zero bandwidth fees verified for Arch package delta distribution.\n\n"
                "Cloudflare Storage Operations"
            ),
            "body_html": None,
            "unread": False,
            "starred": False,
            "cas_sha256": "2c26b46b68ffc68ff99b453c1d304134",
            "dmarc": {"spf": "pass", "dkim": "pass", "dmarc": "pass", "trusted": True},
            "attachments": [],
        },
        {
            "id": "msg-arch-kernel",
            "thread_id": "thr-arch-kernel",
            "account_id": "uka@linux.do",
            "folder": "inbox",
            "from_name": "Arch Linux",
            "from_email": "announce@lists.archlinux.org",
            "to": ["uka@linux.do"],
            "subject": "linux 6.18.2-arch1 released",
            "time_short": "09:05",
            "date_full": "Dec 18, 2026 · 09:05",
            "snippet": "Kernel 6.18.2 lands Xe Lunar Lake & amdgpu Radeon 780M power fixes",
            "body_plain": (
                "linux 6.18.2-arch1-1 is now available in the core repository.\n\n"
                "Highlights:\n"
                "• drm/xe: Improved PSR2 stability on Intel Lunar Lake & Panther Lake panels.\n"
                "• drm/amdgpu: Lower idle power draw on Ryzen 7 H 255 / Radeon 780M.\n"
                "• btrfs: Faster snapshot sync when paired with Limine bootloader overlays.\n\n"
                "Snapper pre-update snapshots are recommended before upgrading."
            ),
            "body_html": None,
            "unread": False,
            "starred": False,
            "cas_sha256": "4e07408562bedb8b60ce05c1decfe3ad",
            "dmarc": {"spf": "pass", "dkim": "pass", "dmarc": "pass", "trusted": True},
            "attachments": [],
        },
        {
            "id": "msg-rust-weekly",
            "thread_id": "thr-rust-weekly",
            "account_id": "uka@linux.do",
            "folder": "inbox",
            "from_name": "Rust Weekly",
            "from_email": "editors@this-week-in-rust.org",
            "to": ["uka@linux.do"],
            "subject": "This Week in Rust #630",
            "time_short": "Yesterday",
            "date_full": "Dec 17, 2026 · 19:30",
            "snippet": "Cargo workspace resolver updates, async trait ergonomics, crate picks",
            "body_plain": (
                "Hello Rustaceans!\n\n"
                "Welcome to issue #630 of This Week in Rust.\n\n"
                "• Updates from the Rust Project: faster incremental LLVM codegen.\n"
                "• Crate of the Week: local-first email MIME parser with zero-copy decoding.\n"
                "• Call for Participation: Wayland desktop shell protocols in Rust.\n\n"
                "Read the full edition locally."
            ),
            "body_html": (
                '<p>Issue 630</p>'
                '<img src="https://this-week-in-rust.org/assets/banner.png">'
                '<img src="https://analytics.rust-weekly.example/t.gif">'
            ),
            "unread": False,
            "starred": True,
            "cas_sha256": "6b86b273ff34fce19d6b804eff5a3f57",
            "dmarc": {"spf": "pass", "dkim": "pass", "dmarc": "pass", "trusted": True},
            "attachments": [],
        },
        {
            "id": "msg-fastmail-sync",
            "thread_id": "thr-fastmail-sync",
            "account_id": "dev@163.com",
            "folder": "inbox",
            "from_name": "Fastmail",
            "from_email": "status@fastmail.com",
            "to": ["dev@163.com"],
            "subject": "IMAP IDLE Sync Health Report",
            "time_short": "Yesterday",
            "date_full": "Dec 17, 2026 · 15:10",
            "snippet": "99.98% uptime across IMAP TLS 993 and JMAP push endpoints",
            "body_plain": (
                "Monthly IMAP IDLE & SMTP Submission Health Summary:\n\n"
                "• IMAP TLS (port 993) availability: 99.98%\n"
                "• Median IDLE notification delivery latency: 142 ms\n"
                "• DMARC strict alignment compliance: 100%\n\n"
                "No client-side reconfiguration is required."
            ),
            "body_html": None,
            "unread": False,
            "starred": False,
            "cas_sha256": "d4735e3a265e16eee03f59718b9b5d03",
            "dmarc": {"spf": "pass", "dkim": "pass", "dmarc": "pass", "trusted": True},
            "attachments": [],
        },
        {
            "id": "msg-otp-security",
            "thread_id": "thr-otp-security",
            "account_id": "dev@163.com",
            "folder": "inbox",
            "from_name": "GitHub Security",
            "from_email": "noreply@github.com",
            "to": ["dev@163.com"],
            "subject": "Sign-in verification code (2FA)",
            "time_short": "Dec 16",
            "date_full": "Dec 16, 2026 · 22:08",
            "snippet": "Your one-time verification code is 884122 · expires in 10 minutes",
            "body_plain": (
                "A sign-in attempt requires further verification.\n\n"
                "Use verification code 884122 to authorize your workstation login.\n"
                "If you did not request this OTP, rotate your SSH keys immediately."
            ),
            "body_html": None,
            "unread": True,
            "starred": False,
            "cas_sha256": "4b227777d4dd1fc61c6f884f48641d02",
            "dmarc": {"spf": "pass", "dkim": "pass", "dmarc": "pass", "trusted": True},
            "attachments": [],
        },
        {
            "id": "msg-163-rfc2971",
            "thread_id": "thr-163-rfc2971",
            "account_id": "dev@163.com",
            "folder": "inbox",
            "from_name": "NetEase 163",
            "from_email": "service@163.com",
            "to": ["dev@163.com"],
            "subject": "IMAP ID (RFC 2971) Client Authorized",
            "time_short": "Dec 15",
            "date_full": "Dec 15, 2026 · 10:45",
            "snippet": "Nuka Mail registered with App Password and GB18030 charset fallback",
            "body_plain": (
                "Your NetEase 163 mailbox accepted the RFC 2971 IMAP ID handshake from Nuka Mail.\n\n"
                "• IMAP Server: imap.163.com:993 (TLS)\n"
                "• SMTP Server: smtp.163.com:465 (TLS)\n"
                "• Legacy Charset Fallback: GB18030 active for historical mail headers."
            ),
            "body_html": None,
            "unread": True,
            "starred": False,
            "cas_sha256": "ef2d127de37b942baad06145e54b0c61",
            "dmarc": {"spf": "pass", "dkim": "pass", "dmarc": "pass", "trusted": True},
            "attachments": [],
        },
        {
            "id": "msg-sent-hypr",
            "thread_id": "thr-sent-hypr",
            "account_id": "uka@linux.do",
            "folder": "sent",
            "from_name": "uka@linux.do",
            "from_email": "uka@linux.do",
            "to": ["maintainers@nukaos.dev"],
            "subject": "Re: Obsidian theme token parity across desktop apps",
            "time_short": "Dec 16",
            "date_full": "Dec 16, 2026 · 18:12",
            "snippet": "Synced matte #0E0E13 background and #D4AF37 accents across mail and bar",
            "body_plain": (
                "All desktop applications now consume the single-source obsidian palette.\n\n"
                "Champagne gold (#D4AF37) is reserved strictly for unread indicators, active "
                "navigation bars, primary CTAs, and focused form inputs."
            ),
            "body_html": None,
            "unread": False,
            "starred": False,
            "cas_sha256": "e7f6c011776e8db7cd330b54174fd76f",
            "dmarc": {"spf": "pass", "dkim": "pass", "dmarc": "pass", "trusted": True},
            "attachments": [],
        },
        {
            "id": "msg-draft-release",
            "thread_id": "thr-draft-release",
            "account_id": "uka@linux.do",
            "folder": "drafts",
            "from_name": "Draft · uka@linux.do",
            "from_email": "uka@linux.do",
            "to": ["community@linux.do"],
            "subject": "NukaOS Phase 3 Native Mail Preview Notes",
            "time_short": "Draft",
            "date_full": "Saved locally · Draft",
            "snippet": "18 built-in mail presets, CAS deduplication, and 5-step PrivacyGuard",
            "body_plain": (
                "Hi Linux.do community,\n\n"
                "Nuka Mail is now ready for preview testing with 18 built-in provider presets "
                "(including Linux.do, NetEase 163/126 RFC 2971, QQ/Foxmail, and enterprise suites).\n\n"
                "Draft-only mode guarantees AI tooling can never send email automatically."
            ),
            "body_html": None,
            "unread": False,
            "starred": False,
            "cas_sha256": "7902699be42c8a8e46fbbb4501726517",
            "dmarc": {"spf": "pass", "dkim": "pass", "dmarc": "pass", "trusted": True},
            "attachments": [],
        },
        {
            "id": "msg-archive-dmarc",
            "thread_id": "thr-archive-dmarc",
            "account_id": "dev@163.com",
            "folder": "archive",
            "from_name": "Postmaster",
            "from_email": "postmaster@nukaos.dev",
            "to": ["dev@163.com"],
            "subject": "DMARC Aggregate Alignment Report · 100% Pass",
            "time_short": "Dec 12",
            "date_full": "Dec 12, 2026 · 08:00",
            "snippet": "SPF and DKIM alignment verified for 1,248 outbound messages",
            "body_plain": (
                "Weekly DMARC aggregate summary for nukaos.dev:\n\n"
                "• Total messages inspected: 1,248\n"
                "• SPF aligned pass: 100%\n"
                "• DKIM aligned pass: 100%\n"
                "• Policy enforced: p=reject"
            ),
            "body_html": None,
            "unread": False,
            "starred": False,
            "cas_sha256": "2c624232cdd221771294dfbb310aca00",
            "dmarc": {"spf": "pass", "dkim": "pass", "dmarc": "pass", "trusted": True},
            "attachments": [],
        },
    ]


_PROVIDER_HELP_URLS: dict[str, str] = {
    "gmail": "https://myaccount.google.com/apppasswords",
    "outlook": "https://account.live.com/proofs/AppPassword",
    "icloud": "https://appleid.apple.com/account/manage",
    "qq": "https://service.mail.qq.com/detail/0/75",
    "netease-163": "https://help.mail.163.com/faqDetail.do?code=d7a5dc8471cd0c0e8b4b8f4f8e49998b374173cfe9171305fa1ce630d7f67ac2cda80145a1742516",
    "netease-126": "https://help.mail.163.com/faqDetail.do?code=d7a5dc8471cd0c0e8b4b8f4f8e49998b374173cfe9171305fa1ce630d7f67ac2cda80145a1742516",
    "fastmail": "https://app.fastmail.com/settings/security/apps",
    "yahoo": "https://login.yahoo.com/myaccount/security/app-password/",
    "linux-do": "https://linux.do",
}


def _lookup_thunderbird_ispdb(domain: str, timeout: float = 3.5) -> dict[str, Any] | None:
    """Query standard Thunderbird ISPDB / RFC autoconfig XML (open-source mail client pattern)."""
    clean = domain.strip().lower()
    if not clean or "." not in clean:
        return None
    urls = [
        f"https://autoconfig.thunderbird.net/v1.1/{urllib.parse.quote(clean)}",
        f"https://autoconfig.{clean}/mail/config-v1.1.xml",
        f"https://{clean}/.well-known/autoconfig/mail/config-v1.1.xml",
    ]
    for url in urls:
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "NukaOS-Mail/0.2"})
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                if resp.status != 200:
                    continue
                xml_bytes = resp.read(65536)
            root = ET.fromstring(xml_bytes)
            provider = root.find(".//emailProvider")
            if provider is None:
                continue
            disp = provider.findtext("displayShortName") or provider.findtext("displayName") or clean
            imap_host = ""
            imap_port = 993
            smtp_host = ""
            smtp_port = 465
            auth_mode = "app-password"
            for inc in provider.findall("incomingServer"):
                if inc.attrib.get("type") == "imap":
                    h = (inc.findtext("hostname") or "").strip()
                    p = int((inc.findtext("port") or "993").strip() or "993")
                    auths = [a.text.strip().lower() for a in inc.findall("authentication") if a.text]
                    if "oauth2" in auths:
                        auth_mode = "o-auth2-pkce"
                    if h:
                        imap_host, imap_port = h, p
                        break
            for out in provider.findall("outgoingServer"):
                if out.attrib.get("type") == "smtp":
                    h = (out.findtext("hostname") or "").strip()
                    p = int((out.findtext("port") or "465").strip() or "465")
                    if h:
                        smtp_host, smtp_port = h, p
                        break
            if imap_host and smtp_host:
                return {
                    "matched": True,
                    "ispdb": True,
                    "id": "generic-imap",
                    "label": disp.strip(),
                    "imap_host": imap_host,
                    "imap_port": imap_port,
                    "smtp_host": smtp_host,
                    "smtp_port": smtp_port,
                    "auth": auth_mode,
                    "auth_short": "OAuth2" if auth_mode == "o-auth2-pkce" else "App Password",
                    "auth_label": "OAuth2 / App Password" if auth_mode == "o-auth2-pkce" else "App Password",
                    "requires_rfc2971_id": False,
                    "legacy_charset": "",
                }
        except Exception:
            continue
    return None


def _open_url_on_new_workspace(url: str) -> None:
    """Open an external browser / Little Zen sign-in URL cleanly on an empty Hyprland workspace."""
    if not url:
        return
    if os.name == "posix" and os.environ.get("HYPRLAND_INSTANCE_SIGNATURE") and shutil.which("hyprctl"):
        try:
            res = subprocess.run(
                ["hyprctl", "workspaces", "-j"],
                capture_output=True,
                text=True,
                timeout=1.5,
                check=False,
            )
            used: set[int] = set()
            if res.returncode == 0 and res.stdout.strip():
                for ws in json.loads(res.stdout):
                    ws_id = ws.get("id")
                    if isinstance(ws_id, int) and ws_id > 0 and int(ws.get("windows", 0) or 0) > 0:
                        used.add(ws_id)
            target_ws = next((i for i in range(1, 10) if i not in used), 2)
            disp = subprocess.run(
                ["hyprctl", "dispatch", f"hl.dsp.focus({{ workspace = {target_ws} }})"],
                capture_output=True,
                text=True,
                timeout=1.5,
                check=False,
            )
            if disp.returncode != 0 or disp.stdout.strip().lower() != "ok":
                subprocess.run(
                    ["hyprctl", "dispatch", "workspace", str(target_ws)],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    timeout=1.5,
                    check=False,
                )
        except Exception:
            pass
        # Open URL cleanly via xdg-open (or zen-browser) detached so it opens on the new workspace
        opener = shutil.which("xdg-open")
        if opener:
            try:
                subprocess.Popen(
                    [opener, url],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    start_new_session=True,
                )
                return
            except OSError:
                pass
    QDesktopServices.openUrl(QUrl(url))


def _start_oauth_pkce_loopback(provider_id: str, email: str) -> tuple[bool, str]:
    """Launch standards-compliant RFC 8252 PKCE browser OAuth2 if client ID is configured; else open App Password setup."""
    if provider_id == "gmail":
        client_id = os.environ.get("NUKA_MAIL_GOOGLE_CLIENT_ID", "").strip()
        auth_endpoint = "https://accounts.google.com/o/oauth2/v2/auth"
        scope = "https://mail.google.com/"
    elif provider_id == "outlook":
        client_id = os.environ.get("NUKA_MAIL_MS_CLIENT_ID", "").strip()
        auth_endpoint = "https://login.microsoftonline.com/common/oauth2/v2.0/authorize"
        scope = "offline_access https://outlook.office.com/IMAP.AccessAsUser.All https://outlook.office.com/SMTP.Send"
    else:
        return False, ""

    if not client_id:
        help_url = _PROVIDER_HELP_URLS.get(provider_id, "")
        if help_url:
            _open_url_on_new_workspace(help_url)
        return False, "opened-app-password"

    verifier = base64.urlsafe_b64encode(secrets.token_bytes(32)).rstrip(b"=").decode("ascii")
    challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode("ascii")).digest()).rstrip(b"=").decode("ascii")
    state = secrets.token_urlsafe(16)

    class _CbHandler(BaseHTTPRequestHandler):
        def do_GET(self) -> None:  # noqa: N802
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.end_headers()
            self.wfile.write(b"<html><body style='font-family:sans-serif;text-align:center;padding:40px'><h3>Sign-in complete</h3><p>You can close this tab and return to Mail.</p></body></html>")

        def log_message(self, _fmt: str, *_args: Any) -> None:
            return

    server = HTTPServer(("127.0.0.1", 0), _CbHandler)
    port = server.server_address[1]
    redirect_uri = f"http://127.0.0.1:{port}/callback"
    params = urllib.parse.urlencode({
        "client_id": client_id,
        "redirect_uri": redirect_uri,
        "response_type": "code",
        "scope": scope,
        "code_challenge": challenge,
        "code_challenge_method": "S256",
        "state": state,
        "login_hint": email,
        "access_type": "offline",
        "prompt": "consent",
    })
    url = f"{auth_endpoint}?{params}"
    threading.Thread(target=lambda: (server.handle_request(), server.server_close()), daemon=True).start()
    _open_url_on_new_workspace(url)
    return True, url


class MailBridge(QObject):
    """Qt6 QML bridge backed by the Rust `nuka-mail` CLI & local JSON CAS store."""

    accountsChanged = Signal()
    messagesChanged = Signal()
    selectedMessageChanged = Signal()
    foldersChanged = Signal()
    privacyResultChanged = Signal()
    statusMessageChanged = Signal()
    presetsChanged = Signal()
    syncingChanged = Signal()
    themeChanged = Signal()
    localeChanged = Signal()
    _syncWorkerFinished = Signal(object)
    ispdbDiscovered = Signal("QVariantMap")

    def __init__(
        self,
        store_dir: Path | None = None,
        preview_mode: bool = False,
        credentials_path: Path | None = None,
        theme_override: str | None = None,
        lang_override: str | None = None,
        watch_config: bool = True,
        parent: QObject | None = None,
    ) -> None:
        super().__init__(parent)
        self._ui_font, self._mono_font = _resolve_fonts()
        self._backend_cmd = _resolve_backend_cmd()
        self._preview_mode = preview_mode
        self._is_dark: bool = _detect_theme_is_dark(theme_override)
        self._is_zh: bool = _detect_locale_is_zh(lang_override)
        self._light_icon_dir: Path | None = None
        self._light_icon_cache: dict[str, str] = {}
        atexit.register(self._cleanup_icon_cache)

        self._store_lock = threading.Lock()
        self._store_dir = (
            store_dir
            if store_dir is not None
            else (
                None
                if preview_mode
                else Path(
                    os.environ.get(
                        "NUKA_MAIL_STORE_DIR",
                        str(Path.home() / ".local" / "share" / "nuka" / "mail"),
                    )
                )
            )
        )
        self._credentials = _CredentialStore(path=credentials_path, readonly=preview_mode)

        self._presets: list[dict[str, Any]] = self._load_presets()
        self._accounts: list[dict[str, Any]] = []
        self._messages: list[dict[str, Any]] = []

        self._active_account: str = "unified"
        self._active_folder: str = "inbox"
        self._search_query: str = ""
        self._unread_only: bool = False
        self._selected_message_id: str = ""
        self._allowed_remote_img_ids: set[str] = set()

        self._privacy_visible: bool = True
        self._privacy_cache: dict[str, dict[str, Any]] = {}
        self._status_message: str = ""
        self._syncing: bool = False

        self._syncWorkerFinished.connect(self._on_sync_worker_finished)

        self._watcher: QFileSystemWatcher | None = None
        self._watch_debounce = QTimer(self)
        self._watch_debounce.setSingleShot(True)
        self._watch_debounce.setInterval(80)
        self._watch_debounce.timeout.connect(self._reload_runtime_config)
        if watch_config:
            self._setup_config_watcher()

        self._load_store()
        self._ensure_valid_selection()
        if self._selected_message_id:
            self.runPrivacyAi(self._selected_message_id)

    def _cleanup_icon_cache(self) -> None:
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
        new_dark = _detect_theme_is_dark(None)
        new_zh = _detect_locale_is_zh(None)
        if new_dark != self._is_dark:
            self._is_dark = new_dark
            self.themeChanged.emit()
        if new_zh != self._is_zh:
            self._is_zh = new_zh
            self.localeChanged.emit()
            self.foldersChanged.emit()
            self.selectedMessageChanged.emit()

    def _tr(self, key: str) -> str:
        table = TRANSLATIONS["zh" if self._is_zh else "en"]
        return table.get(key, TRANSLATIONS["en"].get(key, key))

    def _palette(self) -> dict[str, str]:
        return DARK_PALETTE if self._is_dark else LIGHT_PALETTE

    def _run_cli(self, args: list[str], timeout: float = 10.0) -> Any | None:
        if not self._backend_cmd:
            return None
        cmd = list(self._backend_cmd)
        if self._store_dir is not None:
            cmd.extend(["--store-dir", str(self._store_dir)])
        cmd.extend(args)
        try:
            proc = subprocess.run(
                cmd,
                capture_output=True,
                text=True,
                encoding="utf-8",
                timeout=timeout,
                check=False,
            )
            if proc.returncode == 0 and proc.stdout.strip():
                return json.loads(proc.stdout)
        except (OSError, subprocess.SubprocessError, json.JSONDecodeError):
            return None
        return None

    def _index_path(self) -> Path | None:
        if self._store_dir is None:
            return None
        return self._store_dir / "mail-index.json"

    def _load_store_json(self) -> dict[str, Any]:
        index_path = self._index_path()
        if index_path is None or not index_path.exists():
            return {"accounts": [], "messages": [], "drafts": []}
        try:
            data = json.loads(index_path.read_text(encoding="utf-8"))
            if isinstance(data, dict):
                return {
                    "accounts": list(data.get("accounts") or []),
                    "messages": list(data.get("messages") or []),
                    "drafts": list(data.get("drafts") or []),
                }
        except (OSError, json.JSONDecodeError):
            pass
        return {"accounts": [], "messages": [], "drafts": []}

    def _save_store_json(self, data: dict[str, Any]) -> None:
        index_path = self._index_path()
        if index_path is None or self._preview_mode:
            return
        assert self._store_dir is not None
        (self._store_dir / "cas").mkdir(parents=True, exist_ok=True)
        _atomic_write_json(
            index_path,
            {
                "accounts": list(data.get("accounts") or []),
                "messages": list(data.get("messages") or []),
                "drafts": list(data.get("drafts") or []),
            },
        )

    def _enrich_preset(self, raw: dict[str, Any]) -> dict[str, Any]:
        pid = str(raw.get("id", "generic-imap"))
        domains = list(raw.get("domains") or [])
        auth_raw = str(raw.get("auth", "imap-password"))
        return {
            "id": pid,
            "label": str(raw.get("label", pid)),
            "short_label": _SHORT_LABELS.get(pid, str(raw.get("label", pid))),
            "category": str(raw.get("category", "Custom")),
            "domains": domains,
            "primary_domain": domains[0] if domains else "custom",
            "imap_host": str(raw.get("imap_host", "")),
            "imap_port": int(raw.get("imap_port", 993)),
            "smtp_host": str(raw.get("smtp_host", "")),
            "smtp_port": int(raw.get("smtp_port", 465)),
            "auth": auth_raw,
            "auth_label": _auth_label(auth_raw),
            "auth_short": _auth_short(auth_raw),
            "requires_rfc2971_id": bool(raw.get("requires_rfc2971_id", False)),
            "legacy_charset": str(raw.get("legacy_charset") or ""),
        }

    def _load_presets(self) -> list[dict[str, Any]]:
        cli_presets = self._run_cli(["providers", "--json"])
        source = cli_presets if isinstance(cli_presets, list) and len(cli_presets) >= 18 else _FALLBACK_PRESETS
        return [self._enrich_preset(p) for p in source]

    def _legacy_charset_for_account(self, account_id: str) -> str:
        acct = next((a for a in self._accounts if a["id"] == account_id.lower()), None)
        if acct:
            preset = self.presetById(str(acct.get("provider_id", "generic-imap")))
            return str(preset.get("legacy_charset") or "")
        return ""

    def _normalize_store_message(self, raw: dict[str, Any]) -> dict[str, Any]:
        cas_sha = str(raw.get("cas_sha256", ""))
        attachments = list(raw.get("attachments") or [])
        body_html = raw.get("body_html")
        raw_from = str(raw.get("from", ""))
        subject = str(raw.get("subject", "(No Subject)"))
        body_plain = str(raw.get("body_plain", ""))
        dmarc = dict(raw.get("dmarc") or {"spf": "none", "dkim": "none", "dmarc": "none", "trusted": False})

        # Enrich attachments / MIME / GB18030 details from immutable CAS file when available
        if cas_sha and self._store_dir is not None and not self._preview_mode and not raw.get("body_paragraphs"):
            cas_path = self._store_dir / "cas" / f"{cas_sha}.eml"
            if cas_path.is_file():
                try:
                    if cas_path.stat().st_size < 5 * 1024 * 1024:
                        needs_mime = (
                            "=?" in subject
                            or "=?" in raw_from
                            or "\ufffd" in subject
                            or "\ufffd" in body_plain
                            or body_html is None
                            or not attachments
                            or not dmarc.get("trusted")
                        )
                        if needs_mime:
                            legacy_cs = self._legacy_charset_for_account(str(raw.get("account_id", "")))
                            parsed = _parse_raw_eml(cas_path.read_bytes(), legacy_charset=legacy_cs)
                            if "=?" in subject or "\ufffd" in subject:
                                subject = parsed["subject"]
                            if "=?" in raw_from or "\ufffd" in raw_from:
                                raw_from = parsed["from"]
                            if "\ufffd" in body_plain or "Content-Type:" in body_plain or not body_plain.strip():
                                if parsed["body_plain"]:
                                    body_plain = parsed["body_plain"]
                            if body_html is None and parsed["body_html"]:
                                body_html = parsed["body_html"]
                            if not attachments and parsed["attachments"]:
                                attachments = parsed["attachments"]
                            if (
                                dmarc.get("spf") == "none"
                                and dmarc.get("dkim") == "none"
                                and dmarc.get("dmarc") == "none"
                                and any(parsed["dmarc"].get(k) != "none" for k in ("spf", "dkim", "dmarc"))
                            ):
                                dmarc = parsed["dmarc"]
                except OSError:
                    pass

        from_name, from_email = _parse_from_field(raw_from)
        if raw.get("from_name"):
            from_name = str(raw["from_name"])
        if raw.get("from_email"):
            from_email = str(raw["from_email"])

        date_iso = str(raw.get("date_iso", ""))
        if raw.get("time_short") and raw.get("date_full"):
            time_short = str(raw["time_short"])
            date_full = str(raw["date_full"])
        else:
            parsed_short, parsed_full = _format_email_dates(date_iso)
            time_short = str(raw.get("time_short") or parsed_short)
            date_full = str(raw.get("date_full") or parsed_full)

        body_paragraphs = raw.get("body_paragraphs")
        if not body_paragraphs:
            body_paragraphs = self._plain_to_paragraphs(body_plain)

        snippet = str(raw.get("snippet") or "")
        if not snippet or "\ufffd" in snippet or "Content-Type:" in snippet:
            snippet = re.sub(r"\s+", " ", body_plain).strip()[:140]

        return {
            "id": str(raw.get("id", "")),
            "thread_id": str(raw.get("thread_id", "")),
            "account_id": str(raw.get("account_id", "")),
            "folder": str(raw.get("folder", "inbox")).lower(),
            "from_name": from_name,
            "from_email": from_email,
            "initials": _extract_initials(from_name, from_email),
            "to": list(raw.get("to") or []),
            "to_display": ", ".join(raw.get("to") or []),
            "subject": subject or "(No Subject)",
            "time_short": time_short,
            "date_full": date_full,
            "snippet": snippet,
            "body_plain": body_plain,
            "body_paragraphs": body_paragraphs,
            "body_html": body_html,
            "unread": bool(raw.get("unread", False)),
            "starred": bool(raw.get("starred", False)),
            "cas_sha256": cas_sha,
            "dmarc": dmarc,
            "dmarc_trusted": bool(dmarc.get("trusted", False)),
            "dmarc_badge": _format_dmarc_badge(dmarc),
            "attachments": attachments,
            "summary_hints": list(raw.get("summary_hints") or []),
        }

    def _plain_to_paragraphs(self, body_plain: str) -> list[dict[str, Any]]:
        blocks: list[dict[str, Any]] = []
        for chunk in body_plain.split("\n\n"):
            chunk = chunk.strip()
            if not chunk:
                continue
            lines = [ln.strip() for ln in chunk.splitlines() if ln.strip()]
            if all(ln.startswith(("• ", "- ", "* ")) for ln in lines):
                for ln in lines:
                    item = ln[2:].strip()
                    if ":" in item and item.index(":") < 38:
                        lead, rest = item.split(":", 1)
                        blocks.append({"kind": "bullet", "lead": f"{lead}:", "text": rest.strip()})
                    else:
                        blocks.append({"kind": "bullet", "lead": "", "text": item})
            else:
                blocks.append({"kind": "text", "text": chunk})
        return blocks

    def _load_store(self) -> None:
        """Load isolated preview seed in `--preview` mode, or real local store cleanly in normal mode."""
        if self._preview_mode:
            self._accounts = _seed_accounts()
            self._messages = [self._normalize_store_message(m) for m in _seed_messages()]
            return

        loaded_accounts: list[dict[str, Any]] = []
        loaded_messages: list[dict[str, Any]] = []

        if self._store_dir is not None:
            data = self._load_store_json()
            loaded_accounts = list(data.get("accounts") or [])
            # Set accounts early so _normalize_store_message can inspect provider legacy_charset
            self._accounts = loaded_accounts
            # Newest messages first (Rust `ingest_raw_eml` appends to the end)
            for m in reversed(list(data.get("messages") or [])):
                loaded_messages.append(self._normalize_store_message(m))
            for d in reversed(list(data.get("drafts") or [])):
                loaded_messages.append(
                    self._normalize_store_message(
                        {
                            "id": d.get("id", "draft"),
                            "account_id": d.get("account_id", ""),
                            "folder": "drafts",
                            "from_name": f"Draft · {d.get('account_id', '')}",
                            "from_email": d.get("account_id", ""),
                            "to": d.get("to") or [],
                            "subject": d.get("subject", "(No Subject)"),
                            "time_short": "Draft",
                            "date_full": "Saved locally · Draft",
                            "body_plain": d.get("body_plain", ""),
                            "unread": False,
                            "dmarc": {"spf": "pass", "dkim": "pass", "dmarc": "pass", "trusted": True},
                        }
                    )
                )

        # Real mode starts 100% clean — zero fake demo accounts or fake messages.
        self._accounts = loaded_accounts
        self._messages = loaded_messages

    def _persist_account_to_store(self, acct: dict[str, Any]) -> None:
        if self._store_dir is None or self._preview_mode:
            return
        with self._store_lock:
            cli_acct = self._run_cli(["add-account", acct["email"], "--name", acct["display_name"]])
            needs_sync = cli_acct is None or any(
                cli_acct.get(k) != acct[k]
                for k in ("provider_id", "imap_host", "imap_port", "smtp_host", "smtp_port", "requires_rfc2971_id")
            )
            if needs_sync:
                data = self._load_store_json()
                store_acct = {
                    "id": acct["id"],
                    "email": acct["email"],
                    "display_name": acct["display_name"],
                    "provider_id": acct["provider_id"],
                    "imap_host": acct["imap_host"],
                    "imap_port": int(acct["imap_port"]),
                    "smtp_host": acct["smtp_host"],
                    "smtp_port": int(acct["smtp_port"]),
                    "requires_rfc2971_id": bool(acct["requires_rfc2971_id"]),
                }
                data["accounts"] = [a for a in data["accounts"] if a.get("id") != store_acct["id"]]
                data["accounts"].append(store_acct)
                self._save_store_json(data)

    def _persist_message_flags(self, msg_id: str, **updates: Any) -> None:
        if self._store_dir is None or self._preview_mode:
            return
        with self._store_lock:
            data = self._load_store_json()
            changed = False
            for m in data["messages"]:
                if m.get("id") == msg_id:
                    m.update(updates)
                    changed = True
                    break
            if not changed and data.get("drafts"):
                for idx, d in enumerate(data["drafts"]):
                    if d.get("id") == msg_id:
                        if updates.get("folder") == "trash":
                            data["drafts"].pop(idx)
                        else:
                            d.update(updates)
                        changed = True
                        break
            if changed:
                self._save_store_json(data)

    def _ingest_eml_bytes_or_file(
        self,
        account_id: str,
        *,
        eml_path: Path | None = None,
        raw_bytes: bytes | None = None,
        folder: str = "inbox",
        legacy_charset: str = "",
        unread: bool = True,
    ) -> dict[str, Any] | None:
        """Ingest raw RFC-5322 `.eml` via Rust `nuka-mail ingest` (with direct local CAS fallback)."""
        if raw_bytes is None:
            if eml_path is None or not eml_path.is_file():
                return None
            raw_bytes = eml_path.read_bytes()

        sha = hashlib.sha256(raw_bytes).hexdigest()
        parsed = _parse_raw_eml(raw_bytes, legacy_charset=legacy_charset)

        if self._preview_mode or self._store_dir is None:
            thread_key = re.sub(r"^(re:|fwd:)\s*", "", parsed["subject"], flags=re.IGNORECASE).strip().lower()
            thread_id = f"thr-{hashlib.sha256(thread_key.encode('utf-8')).hexdigest()}"[:16]
            return self._normalize_store_message(
                {
                    "id": sha[:16],
                    "thread_id": thread_id,
                    "account_id": account_id,
                    "folder": folder,
                    "from": parsed["from"],
                    "to": parsed["to"],
                    "subject": parsed["subject"],
                    "date_iso": parsed["date_iso"],
                    "snippet": parsed["snippet"],
                    "body_plain": parsed["body_plain"],
                    "body_html": parsed["body_html"],
                    "unread": unread,
                    "starred": False,
                    "cas_sha256": sha,
                    "dmarc": parsed["dmarc"],
                    "attachments": parsed["attachments"],
                }
            )

        with self._store_lock:
            cas_dir = self._store_dir / "cas"
            cas_dir.mkdir(parents=True, exist_ok=True)
            cas_path = cas_dir / f"{sha}.eml"

            cli_msg: dict[str, Any] | None = None
            if folder == "inbox":
                if eml_path is not None and eml_path.is_file():
                    res = self._run_cli(["ingest", account_id, str(eml_path)])
                    if isinstance(res, dict) and res.get("cas_sha256"):
                        cli_msg = res
                else:
                    tmp_path: Path | None = None
                    try:
                        with tempfile.NamedTemporaryFile(
                            prefix="nuka-imap-",
                            suffix=".eml",
                            dir=str(self._store_dir),
                            delete=False,
                        ) as tmp:
                            tmp.write(raw_bytes)
                            tmp_path = Path(tmp.name)
                        res = self._run_cli(["ingest", account_id, str(tmp_path)])
                        if isinstance(res, dict) and res.get("cas_sha256"):
                            cli_msg = res
                    finally:
                        if tmp_path is not None:
                            try:
                                tmp_path.unlink(missing_ok=True)
                            except OSError:
                                pass

            if cli_msg is not None:
                # Preserve exact Rust CAS bytes; enrich index entry only when MIME/GB18030/folded DMARC improved it.
                hdr_head = raw_bytes[:4096].lower()
                has_mime_encoding = (
                    b"content-transfer-encoding: base64" in hdr_head
                    or b"content-transfer-encoding: quoted-printable" in hdr_head
                    or b"multipart/" in hdr_head
                    or b"charset=gb" in hdr_head
                    or b'charset="gb' in hdr_head
                    or b"charset=euc-kr" in hdr_head
                )
                needs_enrichment = (
                    has_mime_encoding
                    or "=?" in str(cli_msg.get("subject", ""))
                    or "=?" in str(cli_msg.get("from", ""))
                    or "\ufffd" in str(cli_msg.get("subject", ""))
                    or "\ufffd" in str(cli_msg.get("body_plain", ""))
                    or "Content-Type:" in str(cli_msg.get("body_plain", ""))
                    or (cli_msg.get("body_html") is None and parsed["body_html"] is not None)
                    or (
                        not (cli_msg.get("dmarc") or {}).get("trusted")
                        and (cli_msg.get("dmarc") or {}).get("spf") == "none"
                        and any(parsed["dmarc"].get(k) != "none" for k in ("spf", "dkim", "dmarc"))
                    )
                )
                if needs_enrichment:
                    data = self._load_store_json()
                    for entry in data["messages"]:
                        if entry.get("cas_sha256") == cli_msg["cas_sha256"]:
                            entry["subject"] = parsed["subject"]
                            entry["from"] = parsed["from"]
                            if parsed["to"]:
                                entry["to"] = parsed["to"]
                            if parsed["body_plain"]:
                                entry["body_plain"] = parsed["body_plain"]
                                entry["snippet"] = parsed["snippet"]
                            if parsed["body_html"]:
                                entry["body_html"] = parsed["body_html"]
                            if (
                                not (entry.get("dmarc") or {}).get("trusted")
                                and any(parsed["dmarc"].get(k) != "none" for k in ("spf", "dkim", "dmarc"))
                            ):
                                entry["dmarc"] = parsed["dmarc"]
                            cli_msg = dict(entry)
                            break
                    self._save_store_json(data)
                merged = dict(cli_msg)
                merged["attachments"] = parsed["attachments"]
                return self._normalize_store_message(merged)

            # Direct local CAS fallback (or non-inbox folder like `sent`)
            if not cas_path.exists():
                cas_path.write_bytes(raw_bytes)
            thread_key = re.sub(r"^(re:|fwd:)\s*", "", parsed["subject"], flags=re.IGNORECASE).strip().lower()
            thread_id = f"thr-{hashlib.sha256(thread_key.encode('utf-8')).hexdigest()}"[:16]
            store_msg = {
                "id": sha[:16],
                "thread_id": thread_id,
                "account_id": account_id,
                "folder": folder,
                "from": parsed["from"],
                "to": parsed["to"],
                "subject": parsed["subject"],
                "date_iso": parsed["date_iso"],
                "snippet": parsed["snippet"],
                "body_plain": parsed["body_plain"],
                "body_html": parsed["body_html"],
                "unread": unread,
                "starred": False,
                "cas_sha256": sha,
                "dmarc": parsed["dmarc"],
            }
            data = self._load_store_json()
            data["messages"] = [m for m in data["messages"] if m.get("cas_sha256") != sha]
            data["messages"].append(store_msg)
            self._save_store_json(data)
            merged = dict(store_msg)
            merged["attachments"] = parsed["attachments"]
            return self._normalize_store_message(merged)

    def _message_with_sanitized_state(self, msg: dict[str, Any]) -> dict[str, Any]:
        out = dict(msg)
        raw_html = msg.get("body_html")
        allowed = msg["id"] in self._allowed_remote_img_ids
        if raw_html:
            san = _sanitize_html_body(str(raw_html), allow_remote_images=allowed)
            out["blocked_remote_images"] = san["blocked_remote_images"]
            out["stripped_scripts"] = san["stripped_scripts"]
        else:
            out["blocked_remote_images"] = 0
            out["stripped_scripts"] = 0
        out["remote_images_allowed"] = allowed
        out["dmarc_badge"] = _format_dmarc_badge(out.get("dmarc") or {}, is_zh=self._is_zh)
        return out

    def _filtered_messages(self) -> list[dict[str, Any]]:
        q = self._search_query.strip().lower()
        res: list[dict[str, Any]] = []
        for m in self._messages:
            if self._active_account != "unified" and m["account_id"] != self._active_account:
                continue
            if self._active_folder == "starred":
                if not m["starred"] or m["folder"] == "trash":
                    continue
            elif m["folder"] != self._active_folder:
                continue
            if self._unread_only and not m["unread"]:
                continue
            if q:
                hay = f"{m['subject']} {m['from_name']} {m['from_email']} {m['body_plain']} {m['snippet']}".lower()
                if q not in hay:
                    continue
            res.append(m)
        return res

    def _ensure_valid_selection(self) -> None:
        visible = self._filtered_messages()
        if not visible:
            self._selected_message_id = ""
            return
        if not any(m["id"] == self._selected_message_id for m in visible):
            self._selected_message_id = visible[0]["id"]

    # --- QML Properties ---

    @Property(str, constant=True)
    def uiFont(self) -> str:
        return self._ui_font

    @Property(str, constant=True)
    def monoFont(self) -> str:
        return self._mono_font

    @Property(str, constant=True)
    def iconsDirUrl(self) -> str:
        return QUrl.fromLocalFile(str(ICONS_DIR)).toString()

    @Property(bool, notify=themeChanged)
    def isDark(self) -> bool:
        return self._is_dark

    @Property(str, notify=themeChanged)
    def themeKey(self) -> str:
        return "dark" if self._is_dark else "light"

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
    def bgWindow(self) -> str:
        return self._palette()["bgWindow"]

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
    def bgReading(self) -> str:
        return self._palette()["bgReading"]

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
    def bgInput(self) -> str:
        return self._palette()["bgInput"]

    @Property(str, notify=themeChanged)
    def bgSelected(self) -> str:
        return self._palette()["bgSelected"]

    @Property(str, notify=themeChanged)
    def bgSelectedNeutral(self) -> str:
        return self._palette()["bgSelectedNeutral"]

    @Property(str, notify=themeChanged)
    def bgModal(self) -> str:
        return self._palette()["bgModal"]

    @Property(str, notify=themeChanged)
    def bgOverlay(self) -> str:
        return self._palette()["bgOverlay"]

    @Property(str, notify=themeChanged)
    def bgBadge(self) -> str:
        return self._palette()["bgBadge"]

    @Property(str, notify=themeChanged)
    def bgBadgeCount(self) -> str:
        return self._palette()["bgBadgeCount"]

    @Property(str, notify=themeChanged)
    def bgAvatar(self) -> str:
        return self._palette()["bgAvatar"]

    @Property(str, notify=themeChanged)
    def borderAvatar(self) -> str:
        return self._palette()["borderAvatar"]

    @Property(str, notify=themeChanged)
    def border(self) -> str:
        return self._palette()["border"]

    @Property(str, notify=themeChanged)
    def borderHover(self) -> str:
        return self._palette()["borderHover"]

    @Property(str, notify=themeChanged)
    def borderModal(self) -> str:
        return self._palette()["borderModal"]

    @Property(str, notify=themeChanged)
    def divider(self) -> str:
        return self._palette()["divider"]

    @Property(str, notify=themeChanged)
    def subDivider(self) -> str:
        return self._palette()["subDivider"]

    @Property(str, notify=themeChanged)
    def gold(self) -> str:
        return self._palette()["gold"]

    @Property(str, notify=themeChanged)
    def goldEnd(self) -> str:
        return self._palette()["goldEnd"]

    @Property(str, notify=themeChanged)
    def goldHoverStart(self) -> str:
        return self._palette()["goldHoverStart"]

    @Property(str, notify=themeChanged)
    def goldHoverEnd(self) -> str:
        return self._palette()["goldHoverEnd"]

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
    def textSelectedTime(self) -> str:
        return self._palette()["textSelectedTime"]

    @Property(str, notify=themeChanged)
    def textToolbar(self) -> str:
        return self._palette()["textToolbar"]

    @Property(str, notify=themeChanged)
    def statusOk(self) -> str:
        return self._palette()["statusOk"]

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
    def statusWarnBg(self) -> str:
        return self._palette()["statusWarnBg"]

    @Property(str, notify=themeChanged)
    def statusWarnBorder(self) -> str:
        return self._palette()["statusWarnBorder"]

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
    def statusDangerBody(self) -> str:
        return self._palette()["statusDangerBody"]

    @Property(str, notify=themeChanged)
    def dotInactive(self) -> str:
        return self._palette()["dotInactive"]

    @Property(str, notify=themeChanged)
    def toastBg(self) -> str:
        return self._palette()["toastBg"]

    @Property(str, notify=themeChanged)
    def bulletDot(self) -> str:
        return self._palette()["bulletDot"]

    @Property(str, notify=themeChanged)
    def folderHover(self) -> str:
        return self._palette()["folderHover"]

    @Property(str, notify=themeChanged)
    def rowHover(self) -> str:
        return self._palette()["rowHover"]

    @Property(str, notify=themeChanged)
    def tileBg(self) -> str:
        return self._palette()["tileBg"]

    @Property(str, notify=themeChanged)
    def tileBorder(self) -> str:
        return self._palette()["tileBorder"]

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
    def setThemeMode(self, mode: str) -> None:
        new_dark = str(mode).strip().lower() != "light"
        if new_dark != self._is_dark:
            self._is_dark = new_dark
            self.themeChanged.emit()

    @Slot(str)
    def setLanguage(self, lang: str) -> None:
        new_zh = str(lang).strip().lower().startswith("zh")
        if new_zh != self._is_zh:
            self._is_zh = new_zh
            self.localeChanged.emit()
            self.foldersChanged.emit()
            self.selectedMessageChanged.emit()

    @Property(bool, constant=True)
    def previewMode(self) -> bool:
        return self._preview_mode

    @Property(bool, notify=syncingChanged)
    def syncing(self) -> bool:
        return self._syncing

    @Property("QVariantList", notify=presetsChanged)
    def presets(self) -> list[dict[str, Any]]:
        return self._presets

    @Property(int, notify=presetsChanged)
    def presetCount(self) -> int:
        return len(self._presets)

    @Property("QVariantList", notify=accountsChanged)
    def accounts(self) -> list[dict[str, Any]]:
        items: list[dict[str, Any]] = []
        for a in self._accounts:
            unread = sum(
                1 for m in self._messages if m["account_id"] == a["id"] and m["folder"] == "inbox" and m["unread"]
            )
            item = dict(a)
            item["unread_count"] = unread
            item["has_credentials"] = self._credentials.has_password(a["id"])
            items.append(item)
        return items

    @Property(str, notify=accountsChanged)
    def activeAccount(self) -> str:
        return self._active_account

    @Property(str, notify=foldersChanged)
    def activeFolder(self) -> str:
        return self._active_folder

    @Property("QVariantList", notify=foldersChanged)
    def folders(self) -> list[dict[str, Any]]:
        scoped = [
            m
            for m in self._messages
            if self._active_account == "unified" or m["account_id"] == self._active_account
        ]
        inbox_unread = sum(1 for m in scoped if m["folder"] == "inbox" and m["unread"])
        starred_count = sum(1 for m in scoped if m["starred"] and m["folder"] != "trash")
        drafts_count = sum(1 for m in scoped if m["folder"] == "drafts")
        return [
            {"id": "inbox", "label": self._tr("folder_inbox"), "icon": "inbox", "badge": inbox_unread, "accent_badge": True},
            {"id": "starred", "label": self._tr("folder_starred"), "icon": "star", "badge": starred_count, "accent_badge": False},
            {"id": "sent", "label": self._tr("folder_sent"), "icon": "send", "badge": 0, "accent_badge": False},
            {"id": "drafts", "label": self._tr("folder_drafts"), "icon": "draft", "badge": drafts_count, "accent_badge": False},
            {"id": "archive", "label": self._tr("folder_archive"), "icon": "archive", "badge": 0, "accent_badge": False},
            {"id": "trash", "label": self._tr("folder_trash"), "icon": "trash", "badge": 0, "accent_badge": False},
        ]

    @Property(str, notify=messagesChanged)
    def searchQuery(self) -> str:
        return self._search_query

    @Property(bool, notify=messagesChanged)
    def unreadOnly(self) -> bool:
        return self._unread_only

    @Property("QVariantList", notify=messagesChanged)
    def messages(self) -> list[dict[str, Any]]:
        return self._filtered_messages()

    @Property(str, notify=selectedMessageChanged)
    def selectedMessageId(self) -> str:
        return self._selected_message_id

    @Property("QVariantMap", notify=selectedMessageChanged)
    def selectedMessage(self) -> dict[str, Any]:
        for m in self._messages:
            if m["id"] == self._selected_message_id:
                return self._message_with_sanitized_state(m)
        return {}

    @Property(bool, notify=privacyResultChanged)
    def privacyVisible(self) -> bool:
        return self._privacy_visible

    @Property("QVariantMap", notify=privacyResultChanged)
    def privacyResult(self) -> dict[str, Any]:
        return self._privacy_cache.get(self._selected_message_id, {})

    @Property(str, notify=statusMessageChanged)
    def statusMessage(self) -> str:
        return self._status_message

    # --- QML Slots ---

    def _light_icon_url(self, name: str, src_path: Path) -> str:
        cached = self._light_icon_cache.get(name)
        if cached:
            return cached
        if name == "nuka-logo":
            for cand in (
                REPO_ROOT / "assets" / "logo" / "nuka-logo-flat-light.svg",
                Path("/usr/share/nuka/logo/nuka-logo-flat-light.svg"),
            ):
                if cand.is_file():
                    url = QUrl.fromLocalFile(str(cand)).toString()
                    self._light_icon_cache[name] = url
                    return url
        if self._light_icon_dir is None:
            self._light_icon_dir = Path(tempfile.mkdtemp(prefix="nuka-mail-icons-"))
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
        src_path = ICONS_DIR / f"{name}.svg"
        if not src_path.exists():
            return ""
        if self._is_dark:
            return QUrl.fromLocalFile(str(src_path)).toString()
        return self._light_icon_url(name, src_path)

    @Slot()
    def clearStatusMessage(self) -> None:
        if self._status_message:
            self._status_message = ""
            self.statusMessageChanged.emit()

    @Slot(str)
    def selectAccount(self, account_id: str) -> None:
        if self._active_account == account_id:
            return
        self._active_account = account_id
        self._ensure_valid_selection()
        self.accountsChanged.emit()
        self.foldersChanged.emit()
        self.messagesChanged.emit()
        self.selectedMessageChanged.emit()
        if self._privacy_visible and self._selected_message_id:
            self.runPrivacyAi(self._selected_message_id)
        else:
            self.privacyResultChanged.emit()

    @Slot(str)
    def selectFolder(self, folder_id: str) -> None:
        if self._active_folder == folder_id:
            return
        self._active_folder = folder_id
        self._ensure_valid_selection()
        self.foldersChanged.emit()
        self.messagesChanged.emit()
        self.selectedMessageChanged.emit()
        if self._privacy_visible and self._selected_message_id:
            self.runPrivacyAi(self._selected_message_id)
        else:
            self.privacyResultChanged.emit()

    @Slot(str)
    def setSearchQuery(self, query: str) -> None:
        if self._search_query == query:
            return
        self._search_query = query
        self._ensure_valid_selection()
        self.messagesChanged.emit()
        self.selectedMessageChanged.emit()
        if self._privacy_visible and self._selected_message_id:
            self.runPrivacyAi(self._selected_message_id)

    @Slot(str, result="QVariantList")
    def searchLocal(self, query: str) -> list[dict[str, Any]]:
        """Execute zero-network local search via `nuka-mail search --json` (with Python fallback)."""
        if self._store_dir is not None and not self._preview_mode:
            cli_hits = self._run_cli(["search", query, "--json"])
            if isinstance(cli_hits, list):
                return [self._normalize_store_message(m) for m in cli_hits]
        q = query.strip().lower()
        return [
            m
            for m in self._messages
            if not q
            or q in f"{m['subject']} {m['from_name']} {m['from_email']} {m['body_plain']}".lower()
        ]

    @Slot()
    def toggleUnreadOnly(self) -> None:
        self._unread_only = not self._unread_only
        self._ensure_valid_selection()
        self.messagesChanged.emit()
        self.selectedMessageChanged.emit()

    @Slot(str)
    def selectMessage(self, msg_id: str) -> None:
        if self._selected_message_id == msg_id:
            return
        self._selected_message_id = msg_id
        marked_read = False
        for m in self._messages:
            if m["id"] == msg_id and m.get("unread"):
                m["unread"] = False
                self._persist_message_flags(msg_id, unread=False)
                marked_read = True
                break
        if marked_read:
            self.foldersChanged.emit()
            self.accountsChanged.emit()
            self.messagesChanged.emit()
        self.selectedMessageChanged.emit()
        if self._privacy_visible and msg_id:
            self.runPrivacyAi(msg_id)
        else:
            self.privacyResultChanged.emit()

    @Slot(str)
    def toggleStar(self, msg_id: str) -> None:
        new_starred: bool | None = None
        for m in self._messages:
            if m["id"] == msg_id:
                m["starred"] = not m["starred"]
                new_starred = m["starred"]
                break
        if new_starred is not None:
            self._persist_message_flags(msg_id, starred=new_starred)
        self.foldersChanged.emit()
        self.messagesChanged.emit()
        self.selectedMessageChanged.emit()

    @Slot(str)
    def archiveMessage(self, msg_id: str) -> None:
        for m in self._messages:
            if m["id"] == msg_id:
                m["folder"] = "archive"
                m["unread"] = False
                self._persist_message_flags(msg_id, folder="archive", unread=False)
                break
        self._status_message = self._tr("moved_archive")
        self._ensure_valid_selection()
        self.foldersChanged.emit()
        self.accountsChanged.emit()
        self.messagesChanged.emit()
        self.selectedMessageChanged.emit()
        self.statusMessageChanged.emit()

    @Slot(str)
    def trashMessage(self, msg_id: str) -> None:
        for m in self._messages:
            if m["id"] == msg_id:
                m["folder"] = "trash"
                m["unread"] = False
                self._persist_message_flags(msg_id, folder="trash", unread=False)
                break
        self._status_message = self._tr("moved_trash")
        self._ensure_valid_selection()
        self.foldersChanged.emit()
        self.accountsChanged.emit()
        self.messagesChanged.emit()
        self.selectedMessageChanged.emit()
        self.statusMessageChanged.emit()

    @Slot(str)
    def allowRemoteImagesOnce(self, msg_id: str) -> None:
        if not msg_id:
            return
        self._allowed_remote_img_ids.add(msg_id)
        self._status_message = self._tr("remote_allowed_once")
        self.selectedMessageChanged.emit()
        self.statusMessageChanged.emit()

    @Slot()
    def togglePrivacyPanel(self) -> None:
        self._privacy_visible = not self._privacy_visible
        if self._privacy_visible and self._selected_message_id:
            self.runPrivacyAi(self._selected_message_id)
        else:
            self.privacyResultChanged.emit()

    @Slot(str)
    def runPrivacyAi(self, msg_id: str) -> None:
        target = next((m for m in self._messages if m["id"] == msg_id), None)
        if target is None:
            return
        subject = target["subject"]
        plain = target["body_plain"]

        decision = self._run_cli(["privacy-check", "--subject", subject, "--body", plain])
        if not isinstance(decision, dict) or "status" not in decision:
            decision = _check_privacy_guard_python(subject, plain, include_subject=True, user_triggered=True)

        if decision.get("status") == "blocked":
            result = {
                "status": "blocked",
                "reason": str(decision.get("reason", "Blocked by PrivacyGuard")),
                "redactions_applied": 0,
                "bullets": [],
                "redacted_body": "",
            }
        else:
            redactions = int(decision.get("redactions_applied", 0))
            redacted_body = str(decision.get("redacted_body", plain))
            if target.get("summary_hints") and redactions == 0:
                bullets = list(target["summary_hints"])
            else:
                bullets = self._summarize_redacted_locally(subject, redacted_body, redactions)
            result = {
                "status": "allowed",
                "reason": "",
                "redactions_applied": redactions,
                "bullets": bullets,
                "redacted_body": redacted_body,
            }

        self._privacy_cache[msg_id] = result
        self._privacy_visible = True
        self.privacyResultChanged.emit()

    def _summarize_redacted_locally(self, subject: str, redacted_body: str, redactions: int) -> list[str]:
        sentences = [
            s.strip(" •-*")
            for s in re.split(r"(?<=[.!?])\s+|\n+", redacted_body)
            if len(s.strip()) > 22
        ]
        picks = sentences[:2] if sentences else [f"Local redacted overview of '{subject}'."]
        if redactions > 0:
            picks.append(
                f"PrivacyGuard Step 3 redacted {redactions} sensitive token(s) locally before inspection."
            )
        return picks

    @Slot(str, result="QVariantMap")
    def inferProvider(self, email: str) -> dict[str, Any]:
        domain = email.strip().rsplit("@", 1)[1].lower() if "@" in email else ""
        for p in self._presets:
            if domain and domain in p["domains"]:
                out = dict(p)
                out["matched"] = True
                out["help_url"] = _PROVIDER_HELP_URLS.get(p["id"], "")
                return out
        fallback = dict(self._presets[-1])
        fallback["matched"] = False
        fallback["help_url"] = ""
        return fallback

    @Slot(str)
    def discoverDomainAsync(self, email: str) -> None:
        """Asynchronously resolve unknown domains via Mozilla Thunderbird ISPDB / autoconfig XML."""
        clean = email.strip()
        if "@" not in clean:
            return
        domain = clean.rsplit("@", 1)[1].lower()
        if "." not in domain:
            return
        # Skip if already matched locally
        if any(domain in p["domains"] for p in self._presets):
            return

        def _worker() -> None:
            found = _lookup_thunderbird_ispdb(domain, timeout=3.5)
            if found:
                found["domain"] = domain
                self.ispdbDiscovered.emit(found)

        threading.Thread(target=_worker, daemon=True).start()

    @Slot(str, result=str)
    def providerHelpUrl(self, provider_id: str) -> str:
        return _PROVIDER_HELP_URLS.get(provider_id, "")

    @Slot(str)
    def openProviderHelp(self, provider_id: str) -> None:
        url = _PROVIDER_HELP_URLS.get(provider_id, "")
        if url:
            _open_url_on_new_workspace(url)

    @Slot(str, str)
    def startBrowserOAuth(self, provider_id: str, email: str) -> None:
        if self._preview_mode:
            self._status_message = "Preview mode: OAuth2 browser sign-in ready"
            self.statusMessageChanged.emit()
            return
        started, reason = _start_oauth_pkce_loopback(provider_id, email)
        if started:
            self._status_message = (
                "已打开浏览器完成 OAuth2 授权登录" if self._is_zh else "Opened browser for OAuth2 sign-in"
            )
        elif reason == "opened-app-password":
            self._status_message = (
                "已为您打开应用专用密码页面，生成后粘贴到下方密码框即可登录"
                if self._is_zh
                else "Opened App Password page in browser — paste the generated code below"
            )
        else:
            self._status_message = (
                "请使用下方应用专用密码登录" if self._is_zh else "Use an App Password below to sign in"
            )
        self.statusMessageChanged.emit()

    @Slot(str, result="QVariantMap")
    def presetById(self, preset_id: str) -> dict[str, Any]:
        for p in self._presets:
            if p["id"] == preset_id:
                return dict(p)
        return dict(self._presets[-1])

    @Slot(str, str, str, str, int, str, int, result=bool)
    @Slot(str, str, str, str, int, str, int, str, result=bool)
    def addAccount(
        self,
        email: str,
        display_name: str,
        provider_id: str,
        imap_host: str,
        imap_port: int,
        smtp_host: str,
        smtp_port: int,
        password: str = "",
    ) -> bool:
        clean_email = email.strip()
        if "@" not in clean_email or "." not in clean_email.split("@", 1)[1]:
            self._status_message = "Enter a valid email address"
            self.statusMessageChanged.emit()
            return False

        preset = self.presetById(provider_id)
        label = display_name.strip() or preset["short_label"]
        resolved_imap_host = imap_host.strip() or preset["imap_host"]
        resolved_imap_port = int(imap_port or preset["imap_port"] or 993)
        resolved_smtp_host = smtp_host.strip() or preset["smtp_host"]
        resolved_smtp_port = int(smtp_port or preset["smtp_port"] or 465)

        acct = {
            "id": clean_email.lower(),
            "email": clean_email,
            "display_name": label,
            "provider_id": preset["id"],
            "imap_host": resolved_imap_host,
            "imap_port": resolved_imap_port,
            "smtp_host": resolved_smtp_host,
            "smtp_port": resolved_smtp_port,
            "requires_rfc2971_id": bool(preset["requires_rfc2971_id"]),
        }

        if self._store_dir is not None and not self._preview_mode:
            self._persist_account_to_store(acct)
            if password.strip():
                self._credentials.save(
                    account_id=acct["id"],
                    password=password,
                    username=clean_email,
                    imap_host=resolved_imap_host,
                    imap_port=resolved_imap_port,
                    smtp_host=resolved_smtp_host,
                    smtp_port=resolved_smtp_port,
                )

        self._accounts = [a for a in self._accounts if a["id"] != acct["id"]]
        self._accounts.append(acct)
        cred_note = " (credentials saved)" if (password.strip() and not self._preview_mode) else ""
        self._status_message = f"Account added: {clean_email}{cred_note}"
        self.accountsChanged.emit()
        self.foldersChanged.emit()
        self.statusMessageChanged.emit()
        return True

    def _sync_single_account_worker(
        self,
        acct: dict[str, Any],
        existing_shas: set[str],
        limit: int = _DEFAULT_SYNC_LIMIT,
        timeout: float = _DEFAULT_NET_TIMEOUT_SEC,
    ) -> dict[str, Any]:
        acct_id = str(acct["id"])
        acct_email = str(acct.get("email", acct_id))
        cred = self._credentials.get(acct_id)
        if not cred or not str(cred.get("password") or "").strip():
            return {
                "ok": False,
                "account_id": acct_id,
                "fetched": 0,
                "ingested": 0,
                "new_count": 0,
                "error": f"No IMAP credentials saved for {acct_email}. Re-add account with password to sync.",
            }

        preset = self.presetById(str(acct.get("provider_id", "generic-imap")))
        legacy_charset = str(preset.get("legacy_charset") or "")
        try:
            raw_list = _imap_fetch_account_messages(acct, cred, limit=limit, timeout=timeout)
        except (imaplib.IMAP4.error, ssl.SSLError, OSError, TimeoutError, ValueError) as exc:
            return {
                "ok": False,
                "account_id": acct_id,
                "fetched": 0,
                "ingested": 0,
                "new_count": 0,
                "error": f"IMAP sync failed for {acct_email}: {exc}",
            }

        ingested = 0
        new_count = 0
        for raw in raw_list:
            sha = hashlib.sha256(raw).hexdigest()
            cas_exists = self._store_dir is not None and (self._store_dir / "cas" / f"{sha}.eml").is_file()
            if sha in existing_shas and cas_exists:
                ingested += 1
                continue
            msg = self._ingest_eml_bytes_or_file(
                acct_id,
                raw_bytes=raw,
                folder="inbox",
                legacy_charset=legacy_charset,
            )
            if msg is not None:
                ingested += 1
                if sha not in existing_shas:
                    new_count += 1
                    existing_shas.add(sha)

        return {
            "ok": True,
            "account_id": acct_id,
            "fetched": len(raw_list),
            "ingested": ingested,
            "new_count": new_count,
            "error": "",
        }

    @Slot(str, result="QVariantMap")
    def syncAccount(self, account_id: str) -> dict[str, Any]:
        """Synchronize a single account's INBOX over IMAP4_SSL (with NetEase RFC 2971 ID support)."""
        if self._preview_mode:
            self._status_message = "Preview mode — live IMAP sync disabled"
            self.statusMessageChanged.emit()
            return {"ok": False, "account_id": account_id, "fetched": 0, "ingested": 0, "error": "preview-mode"}

        key = (account_id or "").strip().lower()
        acct = next((a for a in self._accounts if a["id"] == key), None)
        if acct is None:
            msg = f"Account not found: {account_id}"
            self._status_message = msg
            self.statusMessageChanged.emit()
            return {"ok": False, "account_id": account_id, "fetched": 0, "ingested": 0, "error": msg}

        self._syncing = True
        self.syncingChanged.emit()
        try:
            existing_shas = {str(m.get("cas_sha256", "")) for m in self._messages if m.get("cas_sha256")}
            res = self._sync_single_account_worker(dict(acct), existing_shas)
            if res["ok"]:
                self._load_store()
                self._ensure_valid_selection()
                self._status_message = (
                    f"Synced {acct['email']}: {res['new_count']} new ({res['fetched']} checked)"
                )
            else:
                self._status_message = str(res["error"])
        finally:
            self._syncing = False
            self.syncingChanged.emit()

        self.accountsChanged.emit()
        self.foldersChanged.emit()
        self.messagesChanged.emit()
        self.selectedMessageChanged.emit()
        self.statusMessageChanged.emit()
        if self._privacy_visible and self._selected_message_id:
            self.runPrivacyAi(self._selected_message_id)
        return res

    @Slot(result="QVariantMap")
    def syncAllAccounts(self) -> dict[str, Any]:
        """Synchronize all configured email accounts over IMAP4_SSL."""
        if self._preview_mode:
            self._status_message = "Preview mode — live IMAP sync disabled"
            self.statusMessageChanged.emit()
            return {"ok": False, "fetched": 0, "ingested": 0, "new_count": 0, "errors": ["preview-mode"]}

        if not self._accounts:
            self._status_message = "Add an email account first to sync IMAP"
            self.statusMessageChanged.emit()
            return {"ok": False, "fetched": 0, "ingested": 0, "new_count": 0, "errors": ["no-accounts"]}

        self._syncing = True
        self.syncingChanged.emit()
        total_fetched = 0
        total_ingested = 0
        total_new = 0
        errors: list[str] = []
        try:
            existing_shas = {str(m.get("cas_sha256", "")) for m in self._messages if m.get("cas_sha256")}
            for acct in list(self._accounts):
                res = self._sync_single_account_worker(dict(acct), existing_shas)
                total_fetched += int(res.get("fetched", 0))
                total_ingested += int(res.get("ingested", 0))
                total_new += int(res.get("new_count", 0))
                if not res.get("ok") and res.get("error"):
                    errors.append(str(res["error"]))
            self._load_store()
            self._ensure_valid_selection()
            if errors and total_ingested == 0:
                self._status_message = errors[0]
            elif errors:
                self._status_message = f"Synced {total_new} new ({len(errors)} account error)"
            else:
                self._status_message = f"IMAP sync complete: {total_new} new ({total_fetched} checked)"
        finally:
            self._syncing = False
            self.syncingChanged.emit()

        self.accountsChanged.emit()
        self.foldersChanged.emit()
        self.messagesChanged.emit()
        self.selectedMessageChanged.emit()
        self.statusMessageChanged.emit()
        if self._privacy_visible and self._selected_message_id:
            self.runPrivacyAi(self._selected_message_id)
        return {
            "ok": len(errors) == 0,
            "fetched": total_fetched,
            "ingested": total_ingested,
            "new_count": total_new,
            "errors": errors,
        }

    @Slot()
    def syncActiveAsync(self) -> None:
        """Non-blocking background IMAP sync for the UI Sync button so the Qt window never freezes."""
        if self._syncing:
            return
        if self._preview_mode:
            self._status_message = "Preview mode — live IMAP sync disabled"
            self.statusMessageChanged.emit()
            return
        if not self._accounts:
            self._status_message = "Add an email account first to sync IMAP"
            self.statusMessageChanged.emit()
            return

        if self._active_account != "unified":
            targets = [dict(a) for a in self._accounts if a["id"] == self._active_account]
        else:
            targets = [dict(a) for a in self._accounts]

        if not targets:
            return

        existing_shas = {str(m.get("cas_sha256", "")) for m in self._messages if m.get("cas_sha256")}
        self._syncing = True
        self._status_message = (
            f"Syncing {targets[0]['email']}..." if len(targets) == 1 else f"Syncing {len(targets)} accounts..."
        )
        self.syncingChanged.emit()
        self.statusMessageChanged.emit()

        def _worker() -> None:
            total_fetched = 0
            total_ingested = 0
            total_new = 0
            errors: list[str] = []
            try:
                for acct in targets:
                    res = self._sync_single_account_worker(acct, existing_shas)
                    total_fetched += int(res.get("fetched", 0))
                    total_ingested += int(res.get("ingested", 0))
                    total_new += int(res.get("new_count", 0))
                    if not res.get("ok") and res.get("error"):
                        errors.append(str(res["error"]))
            except Exception as exc:  # noqa: BLE001
                errors.append(f"Unexpected sync error: {exc}")
            finally:
                self._syncWorkerFinished.emit(
                    {
                        "ok": len(errors) == 0,
                        "fetched": total_fetched,
                        "ingested": total_ingested,
                        "new_count": total_new,
                        "errors": errors,
                    }
                )

        threading.Thread(target=_worker, name="nuka-mail-imap-sync", daemon=True).start()

    @Slot(object)
    def _on_sync_worker_finished(self, summary: dict[str, Any]) -> None:
        self._syncing = False
        self._load_store()
        self._ensure_valid_selection()
        errors = list(summary.get("errors") or [])
        total_fetched = int(summary.get("fetched", 0))
        total_ingested = int(summary.get("ingested", 0))
        total_new = int(summary.get("new_count", 0))
        if errors and total_ingested == 0:
            self._status_message = errors[0]
        elif errors:
            self._status_message = f"Synced {total_new} new ({len(errors)} account error)"
        else:
            self._status_message = f"IMAP sync complete: {total_new} new ({total_fetched} checked)"
        self.syncingChanged.emit()
        self.accountsChanged.emit()
        self.foldersChanged.emit()
        self.messagesChanged.emit()
        self.selectedMessageChanged.emit()
        self.statusMessageChanged.emit()
        if self._privacy_visible and self._selected_message_id:
            self.runPrivacyAi(self._selected_message_id)

    @Slot(str, result=bool)
    def importEmlFile(self, eml_path: str) -> bool:
        """Ingest a local RFC-5322 `.eml` file through Rust `nuka-mail ingest` into CAS storage."""
        raw_path = (eml_path or "").strip()
        if not raw_path:
            return False
        if raw_path.startswith("file:"):
            local_str = QUrl(raw_path).toLocalFile()
        else:
            local_str = raw_path
        src = Path(local_str)
        if not src.is_file():
            self._status_message = f"File not found: {src.name or local_str}"
            self.statusMessageChanged.emit()
            return False

        if self._active_account != "unified" and any(a["id"] == self._active_account for a in self._accounts):
            target_account = self._active_account
        elif self._accounts:
            target_account = self._accounts[0]["id"]
        else:
            target_account = "local@nukaos.local"

        legacy_cs = self._legacy_charset_for_account(target_account) or "gb18030"
        msg = self._ingest_eml_bytes_or_file(
            target_account,
            eml_path=src,
            folder="inbox",
            legacy_charset=legacy_cs,
        )
        if msg is None:
            self._status_message = f"Failed to import .eml: {src.name}"
            self.statusMessageChanged.emit()
            return False

        if self._preview_mode:
            self._messages = [m for m in self._messages if m["cas_sha256"] != msg["cas_sha256"]]
            self._messages.insert(0, msg)
        else:
            self._load_store()

        self._active_folder = "inbox"
        self._selected_message_id = msg["id"]
        self._ensure_valid_selection()
        self._status_message = f"Imported .eml into CAS: {msg['subject']}"
        self.accountsChanged.emit()
        self.foldersChanged.emit()
        self.messagesChanged.emit()
        self.selectedMessageChanged.emit()
        self.statusMessageChanged.emit()
        if self._privacy_visible and self._selected_message_id:
            self.runPrivacyAi(self._selected_message_id)
        return True

    @Slot(str, str, str, str, result=bool)
    def saveDraft(self, account_id: str, to_addr: str, subject: str, body: str) -> bool:
        clean_subject = subject.strip() or "(No Subject)"
        clean_to = to_addr.strip()
        acct = (
            account_id
            if account_id and account_id != "unified"
            else (self._accounts[0]["id"] if self._accounts else "local@nukaos.local")
        )

        digest = hashlib.sha256(f"{acct}:{clean_to}:{clean_subject}:{datetime.now().isoformat()}".encode()).hexdigest()
        cli_draft: dict[str, Any] | None = None
        if self._store_dir is not None and not self._preview_mode:
            with self._store_lock:
                res = self._run_cli(
                    [
                        "create-draft",
                        "--account-id",
                        acct,
                        "--to",
                        clean_to,
                        "--subject",
                        clean_subject,
                        "--body",
                        body,
                    ]
                )
                if isinstance(res, dict) and res.get("id"):
                    cli_draft = res
                else:
                    fallback_id = f"draft-{digest[:10]}"
                    data = self._load_store_json()
                    data["drafts"] = [d for d in data["drafts"] if d.get("id") != fallback_id]
                    data["drafts"].append(
                        {
                            "id": fallback_id,
                            "account_id": acct,
                            "to": [clean_to] if clean_to else [],
                            "subject": clean_subject,
                            "body_plain": body,
                            "in_reply_to": None,
                        }
                    )
                    self._save_store_json(data)

        draft_id = str(cli_draft["id"]) if cli_draft else f"draft-{digest[:10]}"
        draft_msg = self._normalize_store_message(
            {
                "id": draft_id,
                "thread_id": f"thr-{digest[:10]}",
                "account_id": acct,
                "folder": "drafts",
                "from_name": f"Draft · {acct}",
                "from_email": acct,
                "to": [clean_to] if clean_to else [],
                "subject": clean_subject,
                "time_short": "Draft",
                "date_full": "Saved locally · Draft",
                "body_plain": body.strip(),
                "unread": False,
                "starred": False,
                "cas_sha256": digest[:32],
                "dmarc": {"spf": "pass", "dkim": "pass", "dmarc": "pass", "trusted": True},
                "attachments": [],
            }
        )
        self._messages = [m for m in self._messages if not (m["folder"] == "drafts" and m["id"] == draft_id)]
        self._messages.insert(0, draft_msg)
        self._status_message = f"Draft saved locally: {clean_subject}"
        self.foldersChanged.emit()
        self.messagesChanged.emit()
        self.statusMessageChanged.emit()
        return True

    @Slot(str, str, str, result=bool)
    @Slot(str, str, str, str, result=bool)
    def sendDraftMessage(self, to_addr: str, subject: str, body: str, account_id: str = "") -> bool:
        """Send an email over SMTP_SSL (465) or STARTTLS (587) strictly on explicit user click."""
        clean_to = to_addr.strip()
        recipients = [r.strip() for r in re.split(r"[,;]+", clean_to) if r.strip()]
        if not recipients or any("@" not in r for r in recipients):
            self._status_message = "Enter a valid recipient email address before sending"
            self.statusMessageChanged.emit()
            return False

        clean_subject = subject.strip() or "(No Subject)"
        resolved_id = (
            account_id.strip().lower()
            if account_id and account_id != "unified"
            else (self._accounts[0]["id"] if self._accounts else "")
        )
        acct = next((a for a in self._accounts if a["id"] == resolved_id), None)
        if acct is None:
            self.saveDraft(resolved_id or "local@nukaos.local", clean_to, clean_subject, body)
            self._status_message = (
                "Saved to Drafts — add an email account with SMTP credentials in Add Account to send."
            )
            self.statusMessageChanged.emit()
            return False

        if self._preview_mode:
            self.saveDraft(acct["id"], clean_to, clean_subject, body)
            self._status_message = "Preview mode — saved to Drafts (live SMTP disabled)"
            self.statusMessageChanged.emit()
            return False

        cred = self._credentials.get(acct["id"])
        password = str((cred or {}).get("password") or "")
        smtp_host = str(acct.get("smtp_host") or (cred or {}).get("smtp_host") or "").strip()
        smtp_port = int(acct.get("smtp_port") or (cred or {}).get("smtp_port") or 465)
        username = str((cred or {}).get("username") or acct["email"]).strip()

        if not password or not smtp_host:
            self.saveDraft(acct["id"], clean_to, clean_subject, body)
            self._status_message = (
                f"Saved to Drafts — no SMTP credentials saved for {acct['email']}. "
                "Open Add Account and re-save with an App Password / IMAP Password to send."
            )
            self.statusMessageChanged.emit()
            return False

        mime_msg = EmailMessage()
        from_header = (
            email.utils.formataddr((acct["display_name"], acct["email"]))
            if acct.get("display_name")
            else acct["email"]
        )
        mime_msg["From"] = from_header
        mime_msg["To"] = ", ".join(recipients)
        mime_msg["Subject"] = clean_subject
        mime_msg["Date"] = email.utils.formatdate(localtime=True)
        domain = acct["email"].rsplit("@", 1)[1] if "@" in acct["email"] else "nukaos.local"
        mime_msg["Message-ID"] = email.utils.make_msgid(domain=domain)
        mime_msg["User-Agent"] = "Nuka Mail/0.1.0 (NukaOS)"
        mime_msg.set_content(body or "", subtype="plain", charset="utf-8")

        ssl_ctx = ssl.create_default_context()
        try:
            if smtp_port == 465:
                with smtplib.SMTP_SSL(
                    host=smtp_host,
                    port=smtp_port,
                    context=ssl_ctx,
                    timeout=_DEFAULT_NET_TIMEOUT_SEC,
                ) as server:
                    server.login(username, password)
                    server.send_message(mime_msg, from_addr=acct["email"], to_addrs=recipients)
            else:
                with smtplib.SMTP(
                    host=smtp_host,
                    port=smtp_port,
                    timeout=_DEFAULT_NET_TIMEOUT_SEC,
                ) as server:
                    server.ehlo()
                    server.starttls(context=ssl_ctx)
                    server.ehlo()
                    server.login(username, password)
                    server.send_message(mime_msg, from_addr=acct["email"], to_addrs=recipients)
        except (smtplib.SMTPException, ssl.SSLError, OSError, TimeoutError) as exc:
            self.saveDraft(acct["id"], clean_to, clean_subject, body)
            self._status_message = f"SMTP send failed ({exc}) — saved copy to Drafts"
            self.statusMessageChanged.emit()
            return False

        # Archive sent raw RFC-5322 bytes locally in CAS under `sent`
        sent_msg = self._ingest_eml_bytes_or_file(
            acct["id"],
            raw_bytes=mime_msg.as_bytes(),
            folder="sent",
            unread=False,
        )
        self._load_store()
        if sent_msg is not None:
            self._selected_message_id = sent_msg["id"]
        self._ensure_valid_selection()
        self._status_message = f"Message sent to {clean_to} via {smtp_host}:{smtp_port}"
        self.accountsChanged.emit()
        self.foldersChanged.emit()
        self.messagesChanged.emit()
        self.selectedMessageChanged.emit()
        self.statusMessageChanged.emit()
        return True


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="NukaOS Native Mail Client")
    parser.add_argument("--store-dir", type=Path, default=None, help="Override local CAS mail store directory")
    parser.add_argument("--preview", action="store_true", help="Launch with isolated seeded preview mailbox")
    parser.add_argument("--theme", choices=["dark", "light"], default=None, help="Override theme polarity")
    parser.add_argument("--lang", default=None, help="Override UI language (en|zh)")
    args, qt_args = parser.parse_known_args(argv)

    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")
    app = QGuiApplication([sys.argv[0], *qt_args])
    app.setApplicationName("Nuka Mail")
    app.setOrganizationName("NukaOS")

    bridge = MailBridge(
        store_dir=args.store_dir,
        preview_mode=args.preview,
        theme_override=args.theme,
        lang_override=args.lang,
    )
    app.setDesktopFileName("nuka-mail")
    app.setFont(QFont(bridge.uiFont, 10))

    engine = QQmlApplicationEngine()
    engine.rootContext().setContextProperty("mail", bridge)
    engine.load(QUrl.fromLocalFile(str(SCRIPT_DIR / "qml" / "Main.qml")))
    if not engine.rootObjects():
        return 1
    return app.exec()


if __name__ == "__main__":
    sys.exit(main())
