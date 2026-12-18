#!/usr/bin/env python3
"""NukaOS Native OmniMail-Inspired Mail Client (Qt6 QML + PySide6).

Pure matte-obsidian 3-pane desktop mail workbench backed by the Rust `nuka-mail`
CLI engine (`crates/nuka-mail`) and local content-addressed `.eml` JSON store.
"""

from __future__ import annotations

import argparse
from datetime import datetime
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
from typing import Any

from PySide6.QtCore import Property, QObject, QUrl, Signal, Slot
from PySide6.QtGui import QFont, QFontDatabase, QGuiApplication
from PySide6.QtQml import QQmlApplicationEngine

SCRIPT_DIR = Path(__file__).resolve().parent
ICONS_DIR = SCRIPT_DIR / "icons"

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


def _format_dmarc_badge(dmarc: dict[str, Any]) -> str:
    spf = str(dmarc.get("spf", "none")).lower()
    dkim = str(dmarc.get("dkim", "none")).lower()
    dm = str(dmarc.get("dmarc", "none")).lower()
    if dmarc.get("trusted"):
        return "SPF · DKIM · DMARC Pass"
    if spf == "fail" or dkim == "fail" or dm == "fail":
        return "DMARC Verification Failed"
    return "SPF · DKIM · Unverified"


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


class MailBridge(QObject):
    """Qt6 QML bridge backed by the Rust `nuka-mail` CLI & local JSON CAS store."""

    accountsChanged = Signal()
    messagesChanged = Signal()
    selectedMessageChanged = Signal()
    foldersChanged = Signal()
    privacyResultChanged = Signal()
    statusMessageChanged = Signal()
    presetsChanged = Signal()

    def __init__(
        self,
        store_dir: Path | None = None,
        preview_mode: bool = False,
        parent: QObject | None = None,
    ) -> None:
        super().__init__(parent)
        self._ui_font, self._mono_font = _resolve_fonts()
        self._backend_cmd = _resolve_backend_cmd()
        self._preview_mode = preview_mode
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

        self._load_store()
        self._ensure_valid_selection()
        if self._selected_message_id:
            self.runPrivacyAi(self._selected_message_id)

    def _run_cli(self, args: list[str]) -> Any | None:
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
                timeout=4,
                check=False,
            )
            if proc.returncode == 0 and proc.stdout.strip():
                return json.loads(proc.stdout)
        except (OSError, subprocess.SubprocessError, json.JSONDecodeError):
            return None
        return None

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

    def _normalize_store_message(self, raw: dict[str, Any]) -> dict[str, Any]:
        from_name, from_email = _parse_from_field(str(raw.get("from", "")))
        if raw.get("from_name"):
            from_name = str(raw["from_name"])
        if raw.get("from_email"):
            from_email = str(raw["from_email"])
        dmarc = raw.get("dmarc") or {"spf": "none", "dkim": "none", "dmarc": "none", "trusted": False}
        date_iso = str(raw.get("date_iso", ""))
        time_short = str(raw.get("time_short") or (date_iso[:10] if date_iso else "Now"))
        date_full = str(raw.get("date_full") or date_iso or "Local CAS")
        body_plain = str(raw.get("body_plain", ""))
        body_paragraphs = raw.get("body_paragraphs")
        if not body_paragraphs:
            body_paragraphs = self._plain_to_paragraphs(body_plain)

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
            "subject": str(raw.get("subject", "(No Subject)")),
            "time_short": time_short,
            "date_full": date_full,
            "snippet": str(raw.get("snippet") or body_plain.replace("\n", " ")[:120]),
            "body_plain": body_plain,
            "body_paragraphs": body_paragraphs,
            "body_html": raw.get("body_html"),
            "unread": bool(raw.get("unread", False)),
            "starred": bool(raw.get("starred", False)),
            "cas_sha256": str(raw.get("cas_sha256", "")),
            "dmarc": dmarc,
            "dmarc_trusted": bool(dmarc.get("trusted", False)),
            "dmarc_badge": _format_dmarc_badge(dmarc),
            "attachments": list(raw.get("attachments") or []),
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
        loaded_accounts: list[dict[str, Any]] = []
        loaded_messages: list[dict[str, Any]] = []

        if self._store_dir is not None and not self._preview_mode:
            index_path = self._store_dir / "mail-index.json"
            if index_path.exists():
                try:
                    data = json.loads(index_path.read_text(encoding="utf-8"))
                    loaded_accounts = list(data.get("accounts") or [])
                    for m in data.get("messages") or []:
                        loaded_messages.append(self._normalize_store_message(m))
                    for d in data.get("drafts") or []:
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
                except (OSError, json.JSONDecodeError):
                    pass

        if not loaded_accounts and not loaded_messages:
            self._accounts = _seed_accounts()
            self._messages = [self._normalize_store_message(m) for m in _seed_messages()]
        else:
            self._accounts = loaded_accounts or _seed_accounts()
            self._messages = loaded_messages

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
            {"id": "inbox", "label": "Inbox", "icon": "inbox", "badge": inbox_unread, "accent_badge": True},
            {"id": "starred", "label": "Starred", "icon": "star", "badge": starred_count, "accent_badge": False},
            {"id": "sent", "label": "Sent", "icon": "send", "badge": 0, "accent_badge": False},
            {"id": "drafts", "label": "Drafts", "icon": "draft", "badge": drafts_count, "accent_badge": False},
            {"id": "archive", "label": "Archive", "icon": "archive", "badge": 0, "accent_badge": False},
            {"id": "trash", "label": "Trash", "icon": "trash", "badge": 0, "accent_badge": False},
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

    @Slot(str, result=str)
    def iconUrl(self, name: str) -> str:
        return QUrl.fromLocalFile(str(ICONS_DIR / f"{name}.svg")).toString()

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
        self.selectedMessageChanged.emit()
        if self._privacy_visible and msg_id:
            self.runPrivacyAi(msg_id)
        else:
            self.privacyResultChanged.emit()

    @Slot(str)
    def toggleStar(self, msg_id: str) -> None:
        for m in self._messages:
            if m["id"] == msg_id:
                m["starred"] = not m["starred"]
                break
        self.foldersChanged.emit()
        self.messagesChanged.emit()
        self.selectedMessageChanged.emit()

    @Slot(str)
    def archiveMessage(self, msg_id: str) -> None:
        for m in self._messages:
            if m["id"] == msg_id:
                m["folder"] = "archive"
                m["unread"] = False
                break
        self._status_message = "Moved to Archive"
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
                break
        self._status_message = "Moved to Trash"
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
        self._status_message = "Remote images allowed once for this message"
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
                return out
        fallback = dict(self._presets[-1])
        fallback["matched"] = False
        return fallback

    @Slot(str, result="QVariantMap")
    def presetById(self, preset_id: str) -> dict[str, Any]:
        for p in self._presets:
            if p["id"] == preset_id:
                return dict(p)
        return dict(self._presets[-1])

    @Slot(str, str, str, str, int, str, int, result=bool)
    def addAccount(
        self,
        email: str,
        display_name: str,
        provider_id: str,
        imap_host: str,
        imap_port: int,
        smtp_host: str,
        smtp_port: int,
    ) -> bool:
        clean_email = email.strip()
        if "@" not in clean_email or "." not in clean_email.split("@", 1)[1]:
            self._status_message = "Enter a valid email address"
            self.statusMessageChanged.emit()
            return False

        preset = self.presetById(provider_id)
        label = display_name.strip() or preset["short_label"]

        if self._store_dir is not None and not self._preview_mode:
            self._run_cli(["add-account", clean_email, "--name", label])

        acct = {
            "id": clean_email.lower(),
            "email": clean_email,
            "display_name": label,
            "provider_id": preset["id"],
            "imap_host": imap_host.strip() or preset["imap_host"],
            "imap_port": int(imap_port or preset["imap_port"] or 993),
            "smtp_host": smtp_host.strip() or preset["smtp_host"],
            "smtp_port": int(smtp_port or preset["smtp_port"] or 465),
            "requires_rfc2971_id": bool(preset["requires_rfc2971_id"]),
        }
        self._accounts = [a for a in self._accounts if a["id"] != acct["id"]]
        self._accounts.append(acct)
        self._status_message = f"Account added: {clean_email}"
        self.accountsChanged.emit()
        self.statusMessageChanged.emit()
        return True

    @Slot(str, str, str, str, result=bool)
    def saveDraft(self, account_id: str, to_addr: str, subject: str, body: str) -> bool:
        clean_subject = subject.strip() or "(No Subject)"
        clean_to = to_addr.strip()
        acct = account_id if account_id and account_id != "unified" else (
            self._accounts[0]["id"] if self._accounts else "uka@linux.do"
        )

        if self._store_dir is not None and not self._preview_mode:
            self._run_cli(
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

        digest = hashlib.sha256(f"{acct}:{clean_to}:{clean_subject}:{datetime.now().isoformat()}".encode()).hexdigest()
        draft_msg = self._normalize_store_message(
            {
                "id": f"draft-{digest[:10]}",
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
        self._messages.insert(0, draft_msg)
        self._status_message = f"Draft saved locally: {clean_subject}"
        self.foldersChanged.emit()
        self.messagesChanged.emit()
        self.statusMessageChanged.emit()
        return True


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="NukaOS Native Mail Client")
    parser.add_argument("--store-dir", type=Path, default=None, help="Override local CAS mail store directory")
    parser.add_argument("--preview", action="store_true", help="Launch with isolated seeded preview mailbox")
    args, qt_args = parser.parse_known_args(argv)

    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")
    app = QGuiApplication([sys.argv[0], *qt_args])
    app.setApplicationName("Nuka Mail")
    app.setOrganizationName("NukaOS")

    bridge = MailBridge(store_dir=args.store_dir, preview_mode=args.preview)
    app.setFont(QFont(bridge.uiFont, 10))

    engine = QQmlApplicationEngine()
    engine.rootContext().setContextProperty("mail", bridge)
    engine.load(QUrl.fromLocalFile(str(SCRIPT_DIR / "qml" / "Main.qml")))
    if not engine.rootObjects():
        return 1
    return app.exec()


if __name__ == "__main__":
    sys.exit(main())
