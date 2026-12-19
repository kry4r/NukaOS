#!/usr/bin/env python3
"""NukaOS v2.0 Unified Human-in-the-Loop AI & Polkit Approval Floating Card (Qt6 QML + PySide6).

Serves as the single matte Obsidian/Alabaster + Champagne Gold liquid-glass confirmation UI for:
  - Tier 1 User-Mutating AI actions (delete files, send external email, modify user configs)
  - Tier 2 Privileged System mutations (/etc changes, pacman ops, systemd units + Snapper snapshot)
  - Optional parallel password / enrolled-fprintd authentication (zero blocking timeout if no sensor)

CLI usage:
  nuka-approval-ui --request-json '{"tier":"tier2","source":"OpenCode (ACP)","action":"...","guard":"Snapper pre-snapshot #42","diff":"- old\n+ new","require_auth":true}'
Prints JSON decision to stdout and exits 0 (approved) or 1 (denied).
"""

from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import secrets
import shutil
import socket
import subprocess
import sys
from typing import Any


def _try_overlayd_fast_path(argv: list[str]) -> int | None:
    if "--standalone" in argv or "-h" in argv or "--help" in argv or not hasattr(socket, "AF_UNIX"):
        return None
    xdg = os.environ.get("XDG_RUNTIME_DIR") or (f"/run/user/{os.getuid()}" if hasattr(os, "getuid") else "")
    sock_path = os.environ.get("NUKA_OVERLAYD_SOCK") or (os.path.join(xdg, "nuka", "overlayd.sock") if xdg else "")
    if not sock_path or not os.path.exists(sock_path):
        return None
    p = argparse.ArgumentParser(add_help=False)
    p.add_argument("--request-json", default="")
    p.add_argument("--theme", choices=["dark", "light"], default=None)
    p.add_argument("--lang", choices=["en", "zh"], default=None)
    ns, _ = p.parse_known_args(argv)
    req: dict[str, Any] = {}
    if ns.request_json:
        try:
            parsed = json.loads(ns.request_json)
            if not isinstance(parsed, dict):
                print(json.dumps({"approved": False, "reason": "invalid_json: expected object"}))
                return 2
            req = parsed
        except json.JSONDecodeError as exc:
            print(json.dumps({"approved": False, "reason": f"invalid_json: {exc}"}))
            return 2
    timeout = max(120.0, float(req.get("timeout_secs", 60)) + 15.0) if isinstance(req, dict) else 120.0
    payload = {"overlay": "approval", "request": req, "theme": ns.theme, "lang": ns.lang}
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
            s.settimeout(timeout)
            s.connect(sock_path)
            s.sendall((json.dumps(payload, ensure_ascii=False) + "\n").encode("utf-8"))
            buf = bytearray()
            while b"\n" not in buf:
                chunk = s.recv(4096)
                if not chunk:
                    break
                buf.extend(chunk)
        resp = json.loads(buf.split(b"\n", 1)[0].decode("utf-8")) if buf else None
        if isinstance(resp, dict) and "approved" in resp:
            print(json.dumps(resp, ensure_ascii=False))
            return 0 if resp.get("approved") else 1
        return None
    except (OSError, ValueError, json.JSONDecodeError):
        return None


if __name__ == "__main__":
    _overlayd_rc = _try_overlayd_fast_path(sys.argv[1:])
    if _overlayd_rc is not None:
        raise SystemExit(_overlayd_rc)

from PySide6.QtCore import Property, QFileSystemWatcher, QObject, QTimer, QUrl, Signal, Slot  # noqa: E402
from PySide6.QtGui import QFont, QFontDatabase, QGuiApplication  # noqa: E402
from PySide6.QtQml import QQmlApplicationEngine  # noqa: E402

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parent.parent


def _resolve_fonts() -> tuple[str, str]:
    if os.name == "nt":
        win_fonts = Path(os.environ.get("WINDIR", r"C:\Windows")) / "Fonts"
        for ttf in ("segoeui.ttf", "seguisb.ttf", "CascadiaMono.ttf", "consola.ttf", "msyh.ttc"):
            p = win_fonts / ttf
            if p.exists():
                QFontDatabase.addApplicationFont(str(p))
    available = set(QFontDatabase.families())
    ui_font = next((f for f in ("Inter", "Segoe UI", "Microsoft YaHei UI", "Arial") if f in available), "Sans Serif")
    mono_font = next(
        (f for f in ("JetBrainsMono Nerd Font", "JetBrains Mono", "Cascadia Mono", "Consolas") if f in available),
        ui_font,
    )
    return ui_font, mono_font


def _detect_is_dark(override: str | None = None) -> bool:
    if override in ("dark", "light"):
        return override == "dark"
    nuka_dir = Path.home() / ".config" / "nuka"
    gpui = nuka_dir / "gpui-theme.json"
    if gpui.is_file():
        try:
            data = json.loads(gpui.read_text(encoding="utf-8"))
            if "is_dark" in data:
                return bool(data["is_dark"])
            if data.get("mode") in ("dark", "light"):
                return data["mode"] == "dark"
        except Exception:
            pass
    state = nuka_dir / "theme-state.toml"
    if state.is_file():
        try:
            return "light" not in state.read_text(encoding="utf-8").lower()
        except Exception:
            pass
    return True


def _detect_is_zh(override: str | None = None) -> bool:
    if override in ("zh", "en"):
        return override == "zh"
    loc = Path.home() / ".config" / "nuka" / "locale.json"
    if loc.is_file():
        try:
            lang = str(json.loads(loc.read_text(encoding="utf-8")).get("lang", ""))
            if lang:
                return lang.lower().startswith("zh")
        except Exception:
            pass
    return os.environ.get("LANG", "").lower().startswith("zh")


def _detect_enrolled_fingerprint() -> bool:
    """Return True ONLY if real fprintd hardware is present AND the current user has enrolled fingers."""
    if os.name == "nt" or not shutil.which("fprintd-list"):
        return False
    user = os.environ.get("USER", "")
    if not user:
        return False
    try:
        res = subprocess.run(["fprintd-list", user], capture_output=True, text=True, timeout=1.5, check=False)
        if res.returncode != 0:
            return False
        out = res.stdout.lower()
        return ("finger" in out) and ("no fingers enrolled" not in out) and ("no devices available" not in out)
    except Exception:
        return False


def _verify_enrolled_fingerprint() -> bool:
    """Run real fprintd-verify and return True ONLY on verified match."""
    if os.name == "nt" or not shutil.which("fprintd-verify"):
        return False
    user = os.environ.get("USER", "")
    if not user:
        return False
    try:
        res = subprocess.run(
            ["fprintd-verify", user],
            capture_output=True,
            text=True,
            timeout=15.0,
            check=False,
        )
        return res.returncode == 0 and "verify-match" in res.stdout.lower()
    except Exception:
        return False


class ApprovalBridge(QObject):
    themeChanged = Signal()
    stateChanged = Signal()
    decisionMade = Signal(bool, str)

    def __init__(
        self,
        request: dict[str, Any],
        ui_font: str,
        mono_font: str,
        theme_override: str | None = None,
        lang_override: str | None = None,
        preview_fingerprint: bool = False,
    ) -> None:
        super().__init__()
        self._ui_font = ui_font
        self._mono_font = mono_font
        self._theme_override = theme_override
        self._lang_override = lang_override
        self._is_dark = _detect_is_dark(theme_override)
        self._is_zh = _detect_is_zh(lang_override)

        tier_raw = str(request.get("tier") or "tier2").strip().lower()
        self._tier = "tier1" if tier_raw.startswith("tier1") else "tier2"
        self._source = str(request.get("source") or request.get("actor") or "System Guard")
        self._action = str(
            request.get("action")
            or request.get("summary")
            or request.get("action_name")
            or "Privileged system action"
        )
        if request.get("guard"):
            self._guard = str(request["guard"])
        elif request.get("requires_pre_snapshot"):
            self._guard = "Snapper pre-snapshot"
        elif self._tier == "tier1":
            self._guard = "Human-in-the-Loop Audit"
        else:
            self._guard = "Snapper pre-snapshot"
        diff_raw = request.get("diff")
        if diff_raw is None:
            diff_raw = request.get("diff_preview") or ""
        self._diff_lines = self._parse_diff(str(diff_raw))
        self._require_auth = bool(request.get("require_auth", self._tier == "tier2"))
        self._preview_fingerprint = bool(preview_fingerprint)
        self._has_fingerprint = self._preview_fingerprint or _detect_enrolled_fingerprint()
        self._password = ""
        self._error_msg = ""
        self._decision: dict[str, Any] = {"approved": False, "reason": "cancelled", "auth_method": "none"}

        self._watcher = QFileSystemWatcher(self)
        nuka_dir = Path.home() / ".config" / "nuka"
        if nuka_dir.is_dir():
            self._watcher.addPath(str(nuka_dir))
            for fname in ("gpui-theme.json", "theme-state.toml", "locale.json"):
                fp = nuka_dir / fname
                if fp.is_file():
                    self._watcher.addPath(str(fp))
        self._watcher.directoryChanged.connect(self._on_fs_changed)
        self._watcher.fileChanged.connect(self._on_fs_changed)

    @staticmethod
    def _parse_diff(diff_text: str) -> list[dict[str, str]]:
        rows: list[dict[str, str]] = []
        for raw in diff_text.splitlines():
            if not raw.strip():
                continue
            kind = "ctx"
            if raw.startswith("+"):
                kind = "add"
            elif raw.startswith("-"):
                kind = "del"
            rows.append({"kind": kind, "text": raw})
        return rows[:8]

    def _on_fs_changed(self, _path: str) -> None:
        new_dark = _detect_is_dark(self._theme_override)
        new_zh = _detect_is_zh(self._lang_override)
        if new_dark != self._is_dark or new_zh != self._is_zh:
            self._is_dark = new_dark
            self._is_zh = new_zh
            self.themeChanged.emit()

    @Property(bool, notify=themeChanged)
    def isDark(self) -> bool:
        return self._is_dark

    @Property(bool, notify=themeChanged)
    def isZh(self) -> bool:
        return self._is_zh

    @Property(str, constant=True)
    def uiFont(self) -> str:
        return self._ui_font

    @Property(str, constant=True)
    def monoFont(self) -> str:
        return self._mono_font

    @Property(str, constant=True)
    def tierBadge(self) -> str:
        if self._tier == "tier1":
            return "TIER 1 · 审计" if self._is_zh else "TIER 1 · AUDIT"
        return "TIER 2 · 快照护栏" if self._is_zh else "TIER 2 · SNAPSHOT"

    @Property(str, constant=True)
    def sourceText(self) -> str:
        return self._source

    @Property(str, constant=True)
    def actionText(self) -> str:
        return self._action

    @Property(str, constant=True)
    def guardText(self) -> str:
        return self._guard

    @Property("QVariantList", constant=True)
    def diffLines(self) -> list[dict[str, str]]:
        return self._diff_lines

    @Property(bool, constant=True)
    def requireAuth(self) -> bool:
        return self._require_auth

    @Property(bool, constant=True)
    def hasFingerprint(self) -> bool:
        return self._has_fingerprint

    @Property(str, notify=stateChanged)
    def errorMsg(self) -> str:
        return self._error_msg

    @Property(str, notify=themeChanged)
    def bgCard(self) -> str:
        return "#F213131A" if self._is_dark else "#F6FAFAFC"

    @Property(str, notify=themeChanged)
    def bgSurface(self) -> str:
        return "#1B1C24" if self._is_dark else "#F1F2F6"

    @Property(str, notify=themeChanged)
    def bgInput(self) -> str:
        return "#0F1016" if self._is_dark else "#FFFFFF"

    @Property(str, notify=themeChanged)
    def accentBar(self) -> str:
        if self._tier == "tier1":
            return "#6D94B8" if self._is_dark else "#3C648A"
        return "#D9944A" if self._is_dark else "#C2782A"

    @Property(str, notify=themeChanged)
    def btnPrimaryBg(self) -> str:
        return "#F0F0F5" if self._is_dark else "#18181F"

    @Property(str, notify=themeChanged)
    def btnPrimaryFg(self) -> str:
        return "#101016" if self._is_dark else "#FFFFFF"

    @Property(str, notify=themeChanged)
    def borderSubtle(self) -> str:
        return "#2A2B37" if self._is_dark else "#DADCE4"

    @Property(str, notify=themeChanged)
    def badgeBg(self) -> str:
        return "#1A2622" if self._is_dark else "#E7F4EE"

    @Property(str, notify=themeChanged)
    def badgeFg(self) -> str:
        return "#56B08E" if self._is_dark else "#267859"

    @Property(str, notify=themeChanged)
    def borderGold(self) -> str:
        return "#6D94B8" if self._is_dark else "#3C648A"

    @Property(str, notify=themeChanged)
    def goldFg(self) -> str:
        return "#101016" if self._is_dark else "#FFFFFF"

    @Property(str, notify=themeChanged)
    def goldTint(self) -> str:
        return "#1B232D" if self._is_dark else "#E9F0F7"

    @Property(str, notify=themeChanged)
    def textPrimary(self) -> str:
        return "#F2F2F4" if self._is_dark else "#121216"

    @Property(str, notify=themeChanged)
    def textSecondary(self) -> str:
        return "#B2B2C0" if self._is_dark else "#4A4A58"

    @Property(str, notify=themeChanged)
    def textMuted(self) -> str:
        return "#8A8A9A" if self._is_dark else "#666674"

    @Property(str, notify=themeChanged)
    def diffAddBg(self) -> str:
        return "#14261B" if self._is_dark else "#E6F4EA"

    @Property(str, notify=themeChanged)
    def diffAddFg(self) -> str:
        return "#7FD192" if self._is_dark else "#1E6B38"

    @Property(str, notify=themeChanged)
    def diffDelBg(self) -> str:
        return "#2A1518" if self._is_dark else "#FBE9EB"

    @Property(str, notify=themeChanged)
    def diffDelFg(self) -> str:
        return "#F08A8A" if self._is_dark else "#A83232"

    @Property(str, notify=themeChanged)
    def wallpaperUrl(self) -> str:
        wp = REPO_ROOT / "assets" / "wallpapers" / ("nuka-obsidian.jpg" if self._is_dark else "nuka-alabaster.jpg")
        return QUrl.fromLocalFile(str(wp)).toString() if wp.is_file() else ""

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

    @Slot(str)
    def setPassword(self, pwd: str) -> None:
        self._password = pwd
        if self._error_msg:
            self._error_msg = ""
            self.stateChanged.emit()

    @Slot()
    def approve(self) -> None:
        if self._require_auth and not self._password:
            if self._has_fingerprint and not self._preview_fingerprint:
                if not _verify_enrolled_fingerprint():
                    self._error_msg = (
                        "指纹验证未通过，请输入密码"
                        if self._is_zh
                        else "Fingerprint not verified — enter password"
                    )
                    self.stateChanged.emit()
                    return
                method = "fingerprint"
            else:
                self._error_msg = "请输入密码以确认授权" if self._is_zh else "Password required for Tier 2 action"
                self.stateChanged.emit()
                return
        elif self._password:
            method = "password"
        else:
            method = "confirm"
        self._decision = {
            "approved": True,
            "nonce": secrets.token_hex(12),
            "method": method,
            "auth_method": "click" if method == "confirm" else method,
            "tier": self._tier,
            "source": self._source,
            "action": self._action,
        }
        if self._password:
            self._decision["password"] = self._password
        self._password = ""
        self.decisionMade.emit(True, "approved")

    @Slot()
    def deny(self) -> None:
        self._decision = {
            "approved": False,
            "reason": "user_denied",
            "auth_method": "none",
            "tier": self._tier,
            "source": self._source,
            "action": self._action,
        }
        self.decisionMade.emit(False, "user_denied")

    def decision_payload(self) -> dict[str, Any]:
        return self._decision


def main() -> int:
    parser = argparse.ArgumentParser(description="NukaOS AI & Polkit Approval Floating Card")
    parser.add_argument("--request-json", default="")
    parser.add_argument("--theme", choices=["dark", "light"], default=None)
    parser.add_argument("--lang", choices=["en", "zh"], default=None)
    parser.add_argument("--standalone", action="store_true", help="Bypass nuka-overlayd and launch standalone")
    args = parser.parse_args()

    if args.request_json:
        try:
            parsed = json.loads(args.request_json)
            if not isinstance(parsed, dict):
                print(json.dumps({"approved": False, "reason": "invalid_json: expected object"}))
                return 2
            req: dict[str, Any] = parsed
        except json.JSONDecodeError as exc:
            print(json.dumps({"approved": False, "reason": f"invalid_json: {exc}"}))
            return 2
    else:
        req = {
            "tier": "tier2",
            "source": "OpenCode (ACP)",
            "action": "Modify /etc/nftables.d/50-nuka-proxy.nft",
            "guard": "Snapper pre-snapshot #42",
            "diff": "- reject\n+ accept tcp dport 7890",
            "require_auth": True,
        }

    # Play calm approval soundscape cue on Linux
    if os.name != "nt" and shutil.which("nuka-sound"):
        subprocess.Popen(["nuka-sound", "approval-prompt"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    app = QGuiApplication(sys.argv)
    app.setDesktopFileName("nuka-approval-ui")
    ui_font, mono_font = _resolve_fonts()
    app.setFont(QFont(ui_font, 10))

    bridge = ApprovalBridge(req, ui_font, mono_font, theme_override=args.theme, lang_override=args.lang)
    engine = QQmlApplicationEngine()
    engine.rootContext().setContextProperty("approvalBridge", bridge)
    engine.load(QUrl.fromLocalFile(str(SCRIPT_DIR / "qml" / "Main.qml")))
    if not engine.rootObjects():
        return 1

    bridge.decisionMade.connect(lambda _ok, _r: QTimer.singleShot(40, app.quit))
    app.exec()

    payload = bridge.decision_payload()
    print(json.dumps(payload, ensure_ascii=False))
    return 0 if payload.get("approved") else 1


if __name__ == "__main__":
    raise SystemExit(main())
