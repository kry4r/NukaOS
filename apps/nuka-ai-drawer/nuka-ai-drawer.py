#!/usr/bin/env python3
"""NukaOS v2.0 Pure Orca Liquid-Glass AI Drawer (Orca Bots + Orca Agents + Remote Pairing).

Architecture:
  - Zero hardcoded unconfigured agents; exclusively integrates with Orca (`orca` CLI & runtime).
  - Discovers user's real Orca Bots (`orca bot list --json` + `~/.orca/bots/<name>/SOUL.md`)
    and Orca-configured Agents (`orca agent installed --json`), plus paired remote Orca
    environments (`orca environment list --json`).
  - Built-in Bot Manager & Creator (creates `~/.orca/bots/<name>/SOUL.md`, attaches
    `nuka-mcp` via `orca bot tools add`, and opens Bots in Orca via `orca open --new-window --bot`).
  - Built-in Remote Pairing (`orca environment add --name ... --pairing-code ...`) and
    1-click Orca installation (`orca-bin`) when Orca is not yet installed.
"""

from __future__ import annotations

import argparse
import html
import json
import os
import queue
import re
import shutil
import subprocess
import sys
import threading
from pathlib import Path
from typing import Any

# Ensure local sibling module imports work cleanly when invoked from anywhere
_OVERLAYD_CLIENT_DIR = Path(__file__).resolve().parent.parent / "nuka-overlayd"
if _OVERLAYD_CLIENT_DIR.is_dir() and str(_OVERLAYD_CLIENT_DIR) not in sys.path:
    sys.path.insert(0, str(_OVERLAYD_CLIENT_DIR))


def _try_overlayd_fast_path(argv: list[str]) -> int | None:
    if "--standalone" in argv or "--preview-demo" in argv:
        return None
    xdg = os.environ.get("XDG_RUNTIME_DIR", "").strip()
    sock_path = os.environ.get("NUKA_OVERLAYD_SOCK") or (os.path.join(xdg, "nuka", "overlayd.sock") if xdg else "")
    if not sock_path or (os.name != "nt" and not os.path.exists(sock_path)):
        return None
    try:
        from client import send_request  # type: ignore
    except Exception:
        return None

    def _opt(flag: str) -> str:
        if flag in argv:
            idx = argv.index(flag)
            if idx + 1 < len(argv):
                return argv[idx + 1]
        return ""

    payload: dict[str, Any] = {
        "overlay": "aidrawer",
        "image": _opt("--image"),
        "file": _opt("--file"),
        "ocr": _opt("--ocr"),
        "incident": _opt("--incident"),
        "prompt": _opt("--prompt"),
    }
    res = send_request(payload, socket_path=sock_path, timeout=0.6)
    if res and res.get("ok"):
        return 0
    return None


if __name__ == "__main__" and "--no-overlayd" not in sys.argv:
    _overlayd_rc = _try_overlayd_fast_path(sys.argv[1:])
    if _overlayd_rc is not None:
        raise SystemExit(_overlayd_rc)

from PySide6.QtCore import Property, QFileSystemWatcher, QObject, QTimer, QUrl, Signal, Slot  # noqa: E402
from PySide6.QtGui import QFont, QFontDatabase, QGuiApplication  # noqa: E402
from PySide6.QtQml import QQmlApplicationEngine  # noqa: E402

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parent.parent

_INLINE_CODE_RE = re.compile(r"`([^`]+)`")
_BOT_NAME_RE = re.compile(r"^[a-zA-Z0-9][a-zA-Z0-9_-]{0,31}$")


def _format_rich_prose(text: str, is_dark: bool, mono_font: str) -> str:
    """Format assistant prose safely with clean subtle inline monospace highlights."""
    escaped = html.escape(text)
    code_bg = "#21222D" if is_dark else "#ECEAE4"
    code_fg = "#E6E8F0" if is_dark else "#1C1C24"

    def _repl(match: re.Match[str]) -> str:
        inner = match.group(1)
        return (
            f'<span style="font-family:\'{html.escape(mono_font)}\';'
            f'background-color:{code_bg};color:{code_fg};">&nbsp;{inner}&nbsp;</span>'
        )

    return _INLINE_CODE_RE.sub(_repl, escaped).replace("\n", "<br/>")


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
    if os.name == "nt":
        cjk = [f for f in ("Microsoft YaHei UI", "Microsoft YaHei", "SimHei") if f in available]
        if cjk:
            QFont.insertSubstitutions(ui_font, cjk)
    else:
        cjk = [f for f in ("Noto Sans CJK SC", "Source Han Sans CN", "WenQuanYi Micro Hei") if f in available]
        if cjk:
            QFont.insertSubstitutions(ui_font, cjk)
    return ui_font, mono_font


def _detect_is_dark(override: str | None = None) -> bool:
    if override in ("dark", "light"):
        return override == "dark"
    nuka_dir = Path.home() / ".config" / "nuka"
    gpui = nuka_dir / "gpui-theme.json"
    if gpui.is_file():
        try:
            d = json.loads(gpui.read_text(encoding="utf-8"))
            if "is_dark" in d:
                return bool(d["is_dark"])
            if d.get("mode") in ("dark", "light"):
                return d["mode"] == "dark"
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


def _find_orca_bin() -> str | None:
    # On Linux, Stably AI Orca registers its CLI as `orca-ide` (avoiding collision with GNOME's `orca` screen reader).
    for name in ("orca-ide",):
        found = shutil.which(name)
        if found:
            return found
    for candidate in (
        Path("/usr/bin/orca-ide"),
        Path("/opt/Orca/resources/bin/orca-ide"),
        Path("/opt/orca-ide/resources/bin/orca-ide"),
        Path("/opt/orca/resources/bin/orca-ide"),
        Path.home() / ".local" / "bin" / "orca-ide",
        Path.home() / ".local" / "bin" / "orca",
    ):
        if candidate.is_file() and os.access(candidate, os.X_OK):
            return str(candidate)
    if os.name == "nt":
        return shutil.which("orca")
    return None


def _read_soul_summary(soul_path: Path) -> str:
    try:
        for line in soul_path.read_text(encoding="utf-8", errors="replace").splitlines():
            s = line.strip()
            if not s or s.startswith("#") or s.startswith("---"):
                continue
            return s[:84]
    except OSError:
        pass
    return ""


def _probe_orca_status(orca_bin: str | None) -> dict[str, Any]:
    if not orca_bin:
        return {"installed": False, "running": False, "version": ""}
    try:
        res = subprocess.run(
            [orca_bin, "status", "--json"],
            capture_output=True,
            text=True,
            timeout=2.0,
            check=False,
        )
        if res.returncode == 0 and res.stdout.strip():
            payload = json.loads(res.stdout)
            r = payload.get("result") or {}
            rt = r.get("runtime") or {}
            app = r.get("app") or {}
            reachable = bool(rt.get("reachable") or rt.get("state") == "ready" or app.get("running"))
            return {
                "installed": True,
                "running": reachable,
                "version": str(rt.get("appVersion") or ""),
            }
    except Exception:
        pass
    return {"installed": True, "running": False, "version": ""}


def _discover_orca_environments(orca_bin: str | None) -> list[dict[str, Any]]:
    if not orca_bin:
        return []
    try:
        res = subprocess.run(
            [orca_bin, "environment", "list", "--json"],
            capture_output=True,
            text=True,
            timeout=2.5,
            check=False,
        )
        if res.returncode == 0 and res.stdout.strip():
            payload = json.loads(res.stdout)
            r = payload.get("result") or {}
            raw_envs = r.get("environments") or r.get("items") or []
            out: list[dict[str, Any]] = []
            for item in raw_envs:
                if not isinstance(item, dict):
                    continue
                name = str(item.get("name") or item.get("id") or "").strip()
                if not name:
                    continue
                out.append({
                    "id": str(item.get("id") or name),
                    "name": name,
                    "status": str(item.get("status") or item.get("state") or "saved"),
                })
            return out
    except Exception:
        pass
    return []


def _discover_orca_bots(orca_bin: str | None, runtime_running: bool) -> list[dict[str, Any]]:
    """Discover real Orca Bots (`orca bot list --json` + local `~/.orca/bots/<name>/SOUL.md`)."""
    bots_by_name: dict[str, dict[str, Any]] = {}

    if orca_bin and runtime_running:
        try:
            res = subprocess.run(
                [orca_bin, "bot", "list", "--json"],
                capture_output=True,
                text=True,
                timeout=2.5,
                check=False,
            )
            if res.returncode == 0 and res.stdout.strip():
                payload = json.loads(res.stdout)
                raw_bots = (payload.get("result") or {}).get("bots") or []
                for item in raw_bots:
                    if not isinstance(item, dict):
                        continue
                    name = str(item.get("name") or item.get("id") or "").strip()
                    if not name:
                        continue
                    desc = str(item.get("summary") or item.get("description") or item.get("purpose") or "").strip()
                    host = str(item.get("host") or item.get("server") or "").strip()
                    tag = f"Bot · {host}" if host else "Orca Bot"
                    bots_by_name[name] = {
                        "id": f"orca-bot:{name}",
                        "name": name,
                        "tag": tag,
                        "label": f"{name} · {tag}",
                        "description": desc[:84],
                        "kind": "orca-bot",
                        "bot_name": name,
                        "bot_host": host,
                        "installed": True,
                        "cmd": [orca_bin],
                    }
        except Exception:
            pass

    bots_dir = Path.home() / ".orca" / "bots"
    if bots_dir.is_dir():
        try:
            for child in sorted(bots_dir.iterdir(), key=lambda p: p.name.lower()):
                if not child.is_dir() or child.name.startswith("."):
                    continue
                name = child.name
                soul = _read_soul_summary(child / "SOUL.md")
                if name in bots_by_name:
                    if not bots_by_name[name].get("description") and soul:
                        bots_by_name[name]["description"] = soul
                    continue
                bots_by_name[name] = {
                    "id": f"orca-bot:{name}",
                    "name": name,
                    "tag": "Orca Bot",
                    "label": f"{name} · Orca Bot",
                    "description": soul,
                    "kind": "orca-bot",
                    "bot_name": name,
                    "bot_host": "",
                    "installed": bool(orca_bin),
                    "cmd": [orca_bin or "orca"],
                }
        except OSError:
            pass

    return list(bots_by_name.values())


def _discover_orca_agents(orca_bin: str | None, runtime_running: bool) -> list[dict[str, Any]]:
    """Discover real agents configured in Orca (`orca agent installed --json`)."""
    if not orca_bin or not runtime_running:
        return []
    agents: list[dict[str, Any]] = []
    try:
        res = subprocess.run(
            [orca_bin, "agent", "installed", "--json"],
            capture_output=True,
            text=True,
            timeout=2.5,
            check=False,
        )
        if res.returncode == 0 and res.stdout.strip():
            payload = json.loads(res.stdout)
            raw_agents = (payload.get("result") or {}).get("agents") or []
            for item in raw_agents:
                if not isinstance(item, dict):
                    continue
                aid = str(item.get("id") or "").strip()
                name = str(item.get("name") or aid).strip()
                if not aid:
                    continue
                is_default = bool(item.get("default"))
                agents.append({
                    "id": f"orca-agent:{aid}",
                    "name": name,
                    "tag": "Orca · Default" if is_default else "Orca Agent",
                    "label": f"{name} · Orca",
                    "description": "Default Orca agent" if is_default else "Configured in Orca",
                    "kind": "orca-agent",
                    "agent_id": aid,
                    "is_default": is_default,
                    "installed": True,
                    "cmd": [orca_bin],
                })
    except Exception:
        pass
    agents.sort(key=lambda a: (0 if a.get("is_default") else 1, a["name"].lower()))
    return agents


def _discover_orca_state(preview_demo: bool = False) -> dict[str, Any]:
    if preview_demo:
        bots = [
            {
                "id": "orca-bot:nuka-ops",
                "name": "nuka-ops",
                "tag": "Orca Bot",
                "label": "nuka-ops · Orca Bot",
                "description": "NukaOS system diagnostics, proxy routing & guarded ops",
                "kind": "orca-bot",
                "bot_name": "nuka-ops",
                "bot_host": "",
                "installed": True,
                "cmd": ["orca"],
            }
        ]
        agents = [
            {
                "id": "orca-agent:codex",
                "name": "Codex",
                "tag": "Orca · Default",
                "label": "Codex · Orca",
                "description": "Default Orca agent",
                "kind": "orca-agent",
                "agent_id": "codex",
                "is_default": True,
                "installed": True,
                "cmd": ["orca"],
            }
        ]
        return {
            "orca_bin": "orca",
            "installed": True,
            "running": True,
            "version": "1.4.314",
            "bots": bots,
            "agents": agents,
            "backends": [*bots, *agents],
            "environments": [],
        }

    orca_bin = _find_orca_bin()
    status = _probe_orca_status(orca_bin)
    bots = _discover_orca_bots(orca_bin, status["running"])
    agents = _discover_orca_agents(orca_bin, status["running"])
    envs = _discover_orca_environments(orca_bin) if status["running"] else []
    return {
        "orca_bin": orca_bin,
        "installed": status["installed"],
        "running": status["running"],
        "version": status["version"],
        "bots": bots,
        "agents": agents,
        "backends": [*bots, *agents],
        "environments": envs,
    }


def _fetch_context_summary() -> tuple[str, dict[str, Any]]:
    cli = shutil.which("nuka-contextd")
    if cli:
        try:
            res = subprocess.run([cli, "snapshot", "--json"], capture_output=True, text=True, timeout=1.5, check=False)
            if res.returncode == 0 and res.stdout.strip():
                snap = json.loads(res.stdout)
                win = snap.get("active_window") or {}
                label = win.get("title") or win.get("class") or "Active Window"
                return str(label)[:32], snap
        except Exception:
            pass
    return "Active Window", {}


class AiDrawerBridge(QObject):
    themeChanged = Signal()
    messagesChanged = Signal()
    backendChanged = Signal()
    busyChanged = Signal()
    contextChanged = Signal()
    copiedChanged = Signal()
    viewModeChanged = Signal()
    noticeChanged = Signal()

    def __init__(
        self,
        ui_font: str,
        mono_font: str,
        theme_override: str | None = None,
        lang_override: str | None = None,
        initial_image: str = "",
        initial_file: str = "",
        initial_ocr: str = "",
        initial_incident: str = "",
        initial_prompt: str = "",
        preview_demo: bool = False,
    ) -> None:
        super().__init__()
        self._ui_font = ui_font
        self._mono_font = mono_font
        self._theme_override = theme_override
        self._lang_override = lang_override
        self._is_dark = _detect_is_dark(theme_override)
        self._is_zh = _detect_is_zh(lang_override)

        state = _discover_orca_state(preview_demo=preview_demo)
        self._orca_bin: str | None = state["orca_bin"]
        self._orca_available: bool = bool(state["installed"])
        self._installing_orca = False
        self._orca_running: bool = bool(state["running"])
        self._orca_version: str = str(state["version"] or "")
        self._bots: list[dict[str, Any]] = state["bots"]
        self._agents: list[dict[str, Any]] = state["agents"]
        self._backends: list[dict[str, Any]] = state["backends"]
        self._environments: list[dict[str, Any]] = state["environments"]

        self._active_backend = self._pick_preferred_backend()
        self._view_mode = "chat"  # "chat" | "bots" | "pair"
        self._notice_text = ""
        self._notice_is_error = False

        self._last_user_prompt = initial_prompt.strip()
        self._context_label, self._context_snapshot = _fetch_context_summary()
        self._context_active = True
        self._attached_image = initial_image
        self._attached_file = initial_file
        self._attached_ocr = initial_ocr
        self._attached_incident = initial_incident
        self._busy = False
        self._copied_code = ""
        self._messages: list[dict[str, Any]] = []
        self._chunk_queue: queue.Queue[tuple[str, Any]] = queue.Queue()

        if preview_demo:
            self._context_label = "当前窗口" if self._is_zh else "Active Window"
            self._messages = [
                {
                    "role": "user",
                    "text": "端口 7890 连接被拒绝 — 怎么回事？" if self._is_zh else "Port 7890 connection refused — why?",
                    "richText": "",
                    "image": "",
                    "imageName": "",
                    "code": "",
                    "codeStatus": "",
                    "guardFile": "",
                    "guardPatch": "",
                    "guardStatus": "",
                },
                {
                    "role": "assistant",
                    "text": (
                        "已通过 Orca Bot `nuka-ops` 排查完成，并生成放行补丁待审批。"
                        if self._is_zh
                        else "Diagnosed via Orca bot `nuka-ops` and prepared a guarded patch for approval."
                    ),
                    "richText": "",
                    "image": "",
                    "imageName": "",
                    "code": "$ nft list table inet nuka_proxy",
                    "codeStatus": "已执行" if self._is_zh else "Ran",
                    "guardFile": "50-nuka-proxy.nft",
                    "guardPatch": "+ accept tcp dport 7890",
                    "guardStatus": "等待审批" if self._is_zh else "Awaiting approval",
                },
            ]
            self._rebuild_rich_text()
        elif initial_incident or initial_image or initial_file:
            parts = []
            if initial_incident:
                parts.append(f"Incident: {initial_incident}")
            if initial_file:
                parts.append(Path(initial_file).name)
            if initial_ocr:
                parts.append(initial_ocr[:180])
            self._messages.append({
                "role": "user",
                "text": initial_prompt or (" · ".join(parts) if parts else "Context attached"),
                "richText": "",
                "image": QUrl.fromLocalFile(initial_image).toString() if initial_image and Path(initial_image).is_file() else "",
                "imageName": Path(initial_image).name if initial_image else (Path(initial_file).name if initial_file else ""),
                "code": "",
                "codeStatus": "",
                "guardFile": "",
                "guardPatch": "",
                "guardStatus": "",
            })
        elif initial_prompt and self._backends:
            QTimer.singleShot(120, lambda: self.sendPrompt(initial_prompt))

        self._poll_timer = QTimer(self)
        self._poll_timer.setInterval(45)
        self._poll_timer.timeout.connect(self._drain_chunks)
        self._poll_timer.start()

        self._copy_reset_timer = QTimer(self)
        self._copy_reset_timer.setSingleShot(True)
        self._copy_reset_timer.setInterval(1500)
        self._copy_reset_timer.timeout.connect(self._clear_copied)

        self._notice_timer = QTimer(self)
        self._notice_timer.setSingleShot(True)
        self._notice_timer.setInterval(3500)
        self._notice_timer.timeout.connect(self._clear_notice)

        self._watcher = QFileSystemWatcher(self)
        nuka_dir = Path.home() / ".config" / "nuka"
        if nuka_dir.is_dir():
            self._watcher.addPath(str(nuka_dir))
            for fn in ("gpui-theme.json", "theme-state.toml", "locale.json"):
                fp = nuka_dir / fn
                if fp.is_file():
                    self._watcher.addPath(str(fp))
        self._watcher.directoryChanged.connect(self._on_fs_changed)
        self._watcher.fileChanged.connect(self._on_fs_changed)

    def _pick_preferred_backend(self) -> str:
        for b in self._backends:
            if b.get("kind") == "orca-bot":
                return str(b["id"])
        for b in self._backends:
            if b.get("is_default"):
                return str(b["id"])
        return str(self._backends[0]["id"]) if self._backends else ""

    def _rebuild_rich_text(self) -> None:
        for msg in self._messages:
            if msg.get("role") == "assistant":
                msg["richText"] = _format_rich_prose(str(msg.get("text") or ""), self._is_dark, self._mono_font)

    def _clear_copied(self) -> None:
        if self._copied_code:
            self._copied_code = ""
            self.copiedChanged.emit()

    def _set_notice(self, text: str, is_error: bool = False) -> None:
        self._notice_text = text
        self._notice_is_error = is_error
        self.noticeChanged.emit()
        if text:
            self._notice_timer.start()

    def _clear_notice(self) -> None:
        if self._notice_text:
            self._notice_text = ""
            self._notice_is_error = False
            self.noticeChanged.emit()

    def _on_fs_changed(self, _path: str) -> None:
        nd = _detect_is_dark(self._theme_override)
        nz = _detect_is_zh(self._lang_override)
        if nd != self._is_dark or nz != self._is_zh:
            self._is_dark = nd
            self._is_zh = nz
            self._rebuild_rich_text()
            self.themeChanged.emit()
            self.messagesChanged.emit()

    def _drain_chunks(self) -> None:
        changed = False
        while not self._chunk_queue.empty():
            kind, payload = self._chunk_queue.get_nowait()
            if kind == "chunk":
                if self._messages and self._messages[-1]["role"] == "assistant":
                    self._messages[-1]["text"] += str(payload)
                else:
                    self._messages.append({
                        "role": "assistant", "text": str(payload), "richText": "",
                        "image": "", "imageName": "", "code": "", "codeStatus": "",
                        "guardFile": "", "guardPatch": "", "guardStatus": "",
                    })
                changed = True
            elif kind == "orca_state":
                self._orca_bin = payload["orca_bin"]
                self._orca_available = bool(payload["installed"])
                self._orca_running = bool(payload["running"])
                self._orca_version = str(payload["version"] or "")
                self._bots = payload["bots"]
                self._agents = payload["agents"]
                self._backends = payload["backends"]
                self._environments = payload["environments"]
                if not any(b["id"] == self._active_backend for b in self._backends):
                    self._active_backend = self._pick_preferred_backend()
                self.backendChanged.emit()
            elif kind == "orca_install":
                self._installing_orca = False
                if payload:
                    self._set_notice(payload, True)
                    self.backendChanged.emit()
                else:
                    found_bin = _find_orca_bin()
                    if found_bin:
                        self._orca_bin = found_bin
                        self._orca_available = True
                        self.backendChanged.emit()
                        self.startOrcaRuntime()
                    else:
                        self.backendChanged.emit()
                        self._set_notice("安装后未找到 Orca CLI" if self._is_zh else "Orca CLI missing after installation", True)
            elif kind == "notice":
                txt, is_err = payload
                self._set_notice(str(txt), bool(is_err))
            elif kind == "done":
                self._busy = False
                self.busyChanged.emit()
                if os.name != "nt" and shutil.which("nuka-sound"):
                    subprocess.Popen(["nuka-sound", "ai-done"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            elif kind == "error":
                self._busy = False
                if self._messages and self._messages[-1]["role"] == "assistant" and not self._messages[-1]["text"]:
                    self._messages[-1]["text"] = str(payload)
                else:
                    self._messages.append({
                        "role": "assistant", "text": str(payload), "richText": "",
                        "image": "", "imageName": "", "code": "", "codeStatus": "",
                        "guardFile": "", "guardPatch": "", "guardStatus": "",
                    })
                changed = True
                self.busyChanged.emit()
        if changed:
            self._rebuild_rich_text()
            self.messagesChanged.emit()

    def _active_backend_dict(self) -> dict[str, Any] | None:
        for b in self._backends:
            if b["id"] == self._active_backend:
                return b
        return self._backends[0] if self._backends else None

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

    @Property("QVariantList", notify=backendChanged)
    def backends(self) -> list[dict[str, Any]]:
        return self._backends

    @Property("QVariantList", notify=backendChanged)
    def orcaBots(self) -> list[dict[str, Any]]:
        return self._bots

    @Property("QVariantList", notify=backendChanged)
    def orcaAgents(self) -> list[dict[str, Any]]:
        return self._agents

    @Property("QVariantList", notify=backendChanged)
    def orcaEnvironments(self) -> list[dict[str, Any]]:
        return self._environments

    @Property(str, notify=backendChanged)
    def activeBackend(self) -> str:
        return self._active_backend

    @Property(str, notify=backendChanged)
    def activeBackendName(self) -> str:
        cur = self._active_backend_dict()
        if cur:
            return str(cur.get("name", "Orca"))
        return "Orca"

    @Property(str, notify=backendChanged)
    def activeBackendTag(self) -> str:
        cur = self._active_backend_dict()
        if cur:
            return str(cur.get("tag", "Orca"))
        if not self._orca_available:
            return "未安装" if self._is_zh else "Not Installed"
        if not self._orca_running:
            return "未启动" if self._is_zh else "Offline"
        return "无 Bot" if self._is_zh else "No Bots"

    @Property(bool, notify=backendChanged)
    def activeBackendReady(self) -> bool:
        cur = self._active_backend_dict()
        return bool(cur and self._orca_available and self._orca_running)

    @Property(bool, notify=backendChanged)
    def orcaAvailable(self) -> bool:
        return self._orca_available

    @Property(bool, notify=backendChanged)
    def installingOrca(self) -> bool:
        return self._installing_orca

    @Property(bool, notify=backendChanged)
    def orcaRunning(self) -> bool:
        return self._orca_running

    @Property(str, notify=backendChanged)
    def orcaVersion(self) -> str:
        return self._orca_version

    @Property(str, notify=viewModeChanged)
    def viewMode(self) -> str:
        return self._view_mode

    @Property(str, notify=noticeChanged)
    def noticeText(self) -> str:
        return self._notice_text

    @Property(bool, notify=noticeChanged)
    def noticeIsError(self) -> bool:
        return self._notice_is_error

    @Property(str, notify=contextChanged)
    def contextLabel(self) -> str:
        return self._context_label

    @Property(bool, notify=contextChanged)
    def contextActive(self) -> bool:
        return self._context_active

    @Property(str, notify=copiedChanged)
    def copiedCode(self) -> str:
        return self._copied_code

    @Property("QVariantList", notify=messagesChanged)
    def messages(self) -> list[dict[str, Any]]:
        return self._messages

    @Property(bool, notify=busyChanged)
    def busy(self) -> bool:
        return self._busy

    # ── Refined Liquid-Glass Palette ────────────────────────────────────────
    @Property(str, notify=themeChanged)
    def bgCard(self) -> str:
        return "#EE13131A" if self._is_dark else "#F6FAF9F6"

    @Property(str, notify=themeChanged)
    def innerGlint(self) -> str:
        return "#1EFFFFFF" if self._is_dark else "#C0FFFFFF"

    @Property(str, notify=themeChanged)
    def bgSurface(self) -> str:
        return "#1B1C25" if self._is_dark else "#F1EFEA"

    @Property(str, notify=themeChanged)
    def bgToolCard(self) -> str:
        return "#181922" if self._is_dark else "#FFFFFF"

    @Property(str, notify=themeChanged)
    def bgComposer(self) -> str:
        return "#191A23" if self._is_dark else "#FFFFFF"

    @Property(str, notify=themeChanged)
    def bgInput(self) -> str:
        return "#12131A" if self._is_dark else "#F5F4F0"

    @Property(str, notify=themeChanged)
    def bgUserBubble(self) -> str:
        return "#1F2430" if self._is_dark else "#EEF2F8"

    @Property(str, notify=themeChanged)
    def borderUserBubble(self) -> str:
        return "#2A3142" if self._is_dark else "#E1E7F2"

    @Property(str, notify=themeChanged)
    def bgAttachChip(self) -> str:
        return "#191E28" if self._is_dark else "#FFFFFF"

    @Property(str, notify=themeChanged)
    def borderSubtle(self) -> str:
        return "#2A2B36" if self._is_dark else "#E3E0D8"

    @Property(str, notify=themeChanged)
    def borderFocus(self) -> str:
        return "#4B4E62" if self._is_dark else "#B8B5AC"

    @Property(str, notify=themeChanged)
    def ctaBg(self) -> str:
        return "#F2F2F7" if self._is_dark else "#18181F"

    @Property(str, notify=themeChanged)
    def ctaFg(self) -> str:
        return "#111117" if self._is_dark else "#FFFFFF"

    @Property(str, notify=themeChanged)
    def sageAccent(self) -> str:
        return "#4FB585" if self._is_dark else "#2B7A58"

    @Property(str, notify=themeChanged)
    def sagePillBg(self) -> str:
        return "#152920" if self._is_dark else "#E6F4EC"

    @Property(str, notify=themeChanged)
    def sagePillBorder(self) -> str:
        return "#264C3A" if self._is_dark else "#B8DFCA"

    @Property(str, notify=themeChanged)
    def goldAccent(self) -> str:
        return "#D4AF37" if self._is_dark else "#B38B1D"

    @Property(str, notify=themeChanged)
    def textPrimary(self) -> str:
        return "#F2F2F6" if self._is_dark else "#18181E"

    @Property(str, notify=themeChanged)
    def textSecondary(self) -> str:
        return "#B6B7C4" if self._is_dark else "#4E4E5C"

    @Property(str, notify=themeChanged)
    def textMuted(self) -> str:
        return "#7E8090" if self._is_dark else "#7A7A88"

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
    def setViewMode(self, mode: str) -> None:
        if mode in ("chat", "bots", "pair") and mode != self._view_mode:
            self._view_mode = mode
            self.viewModeChanged.emit()

    @Slot(str)
    def selectBackend(self, backend_id: str) -> None:
        if any(b["id"] == backend_id for b in self._backends):
            self._active_backend = backend_id
            self.backendChanged.emit()
            self.setViewMode("chat")

    @Slot()
    def refreshBackends(self) -> None:
        def _worker() -> None:
            st = _discover_orca_state(preview_demo=False)
            self._chunk_queue.put(("orca_state", st))
        threading.Thread(target=_worker, daemon=True).start()

    @Slot()
    def installOrca(self) -> None:
        """Request a guarded package transaction without blocking the drawer."""
        if self._installing_orca:
            return
        self._installing_orca = True
        self.backendChanged.emit()
        zh = self._is_zh
        self._set_notice("正在请求授权安装 Orca…" if zh else "Requesting approval to install Orca…")

        def _worker() -> None:
            error = ""
            try:
                result = subprocess.run(
                    ["/usr/bin/pkexec", "--disable-internal-agent", "/usr/bin/nuka-guardd",
                     "--actor", "gui:nuka-ai-drawer", "pkg-install", "orca-bin"],
                    stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE,
                    text=True, errors="replace", check=False,
                )
                if result.returncode == 126:
                    error = "已取消安装 Orca" if zh else "Orca installation cancelled"
                elif result.returncode:
                    detail = result.stderr.strip()[:160] or f"exit {result.returncode}"
                    error = ("安装 Orca 失败: " if zh else "Orca installation failed: ") + detail
            except OSError as exc:
                error = str(exc)
            self._chunk_queue.put(("orca_install", error))

        threading.Thread(target=_worker, daemon=True).start()

    @Slot()
    def openOrcaDownloadPage(self) -> None:
        opener = shutil.which("zen-browser") or shutil.which("xdg-open")
        if opener:
            try:
                subprocess.Popen([opener, "https://github.com/stablyai/orca/releases"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            except OSError:
                pass

    @Slot()
    def startOrcaRuntime(self) -> None:
        orca_bin = _find_orca_bin()
        if not orca_bin:
            self.installOrca()
            return
        try:
            subprocess.Popen([orca_bin, "open"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            self._set_notice("正在启动 Orca 运行时…" if self._is_zh else "Starting Orca runtime…")
            QTimer.singleShot(2500, self.refreshBackends)
        except OSError as exc:
            self._set_notice(str(exc), True)

    @Slot(str, str, bool)
    def createOrcaBot(self, raw_name: str, purpose: str, attach_nuka_mcp: bool) -> None:
        name = raw_name.strip()
        if not _BOT_NAME_RE.match(name):
            self._set_notice(
                "Bot 名称需为英文/数字/连字符（如 nuka-ops）" if self._is_zh else "Bot name must match [a-zA-Z0-9_-]+ (e.g. nuka-ops)",
                True,
            )
            return
        purpose_clean = purpose.strip() or (
            "NukaOS 个人系统助手，负责桌面诊断、代理分流检查、日志排错与受控运维（遵守 /etc/nuka/AGENTS.md）。"
            if self._is_zh
            else "NukaOS workstation assistant for diagnostics, proxy routing, and guarded ops (follows /etc/nuka/AGENTS.md)."
        )
        bot_dir = Path.home() / ".orca" / "bots" / name
        try:
            bot_dir.mkdir(parents=True, exist_ok=True)
            soul_path = bot_dir / "SOUL.md"
            soul_content = (
                f"# {name}\n\n"
                f"{purpose_clean}\n\n"
                "## NukaOS Operating Contract\n"
                "- Prefer `nuka-mcp` structured tools with `dry_run: true` before mutating system state.\n"
                "- Route privileged system operations through `nuka-guardd` (Snapper pre/post snapshots).\n"
                "- Follow `/etc/nuka/AGENTS.md`.\n"
            )
            soul_path.write_text(soul_content, encoding="utf-8", newline="\n")
        except OSError as exc:
            self._set_notice(str(exc), True)
            return

        zh = self._is_zh

        def _worker() -> None:
            orca_bin = _find_orca_bin()
            mcp_attached = False
            if orca_bin and attach_nuka_mcp:
                mcp_bin = shutil.which("nuka-mcp") or "/usr/bin/nuka-mcp"
                try:
                    res = subprocess.run(
                        [orca_bin, "bot", "tools", "add", mcp_bin, "--name", "nuka-os", "--bot", name, "--json"],
                        capture_output=True,
                        text=True,
                        timeout=6.0,
                        check=False,
                    )
                    mcp_attached = res.returncode == 0
                except Exception:
                    pass
            st = _discover_orca_state(preview_demo=False)
            self._chunk_queue.put(("orca_state", st))
            if zh:
                note = f"已创建 Orca Bot `{name}`" + ("（已挂载 nuka-mcp）" if mcp_attached else "（已写入 ~/.orca/bots/）")
            else:
                note = f"Created Orca bot `{name}`" + (" (nuka-mcp attached)" if mcp_attached else " (saved to ~/.orca/bots/)")
            self._chunk_queue.put(("notice", (note, False)))

        threading.Thread(target=_worker, daemon=True).start()
        self._active_backend = f"orca-bot:{name}"
        self.setViewMode("chat")

    @Slot(str)
    def attachNukaMcpToBot(self, bot_name: str) -> None:
        orca_bin = _find_orca_bin()
        if not orca_bin:
            self._set_notice("请先安装 Orca" if self._is_zh else "Install Orca first", True)
            return
        mcp_bin = shutil.which("nuka-mcp") or "/usr/bin/nuka-mcp"
        zh = self._is_zh

        def _worker() -> None:
            try:
                res = subprocess.run(
                    [orca_bin, "bot", "tools", "add", mcp_bin, "--name", "nuka-os", "--bot", bot_name, "--json"],
                    capture_output=True,
                    text=True,
                    timeout=8.0,
                    check=False,
                )
                if res.returncode == 0:
                    msg = f"已为 `{bot_name}` 挂载 nuka-mcp" if zh else f"Attached nuka-mcp to `{bot_name}`"
                    self._chunk_queue.put(("notice", (msg, False)))
                else:
                    err = (res.stderr or res.stdout or "Failed attaching nuka-mcp").strip()
                    self._chunk_queue.put(("notice", (err[:120], True)))
            except Exception as exc:
                self._chunk_queue.put(("notice", (str(exc)[:120], True)))

        threading.Thread(target=_worker, daemon=True).start()

    @Slot(str, str)
    def pairRemoteOrca(self, env_name: str, pairing_code: str) -> None:
        name = env_name.strip()
        code = pairing_code.strip()
        if not name or not code:
            self._set_notice("请填写环境名称和 Orca 配对码" if self._is_zh else "Enter environment name and Orca pairing code", True)
            return
        orca_bin = _find_orca_bin()
        if not orca_bin:
            self._set_notice("请先安装 Orca CLI（orca-bin）" if self._is_zh else "Install Orca CLI (orca-bin) first", True)
            return
        zh = self._is_zh

        def _worker() -> None:
            try:
                res = subprocess.run(
                    [orca_bin, "environment", "add", "--name", name, "--pairing-code", code, "--json"],
                    capture_output=True,
                    text=True,
                    timeout=15.0,
                    check=False,
                )
                if res.returncode == 0:
                    st = _discover_orca_state(preview_demo=False)
                    self._chunk_queue.put(("orca_state", st))
                    msg = f"已配对远端 Orca 环境 `{name}`" if zh else f"Paired remote Orca environment `{name}`"
                    self._chunk_queue.put(("notice", (msg, False)))
                else:
                    err = (res.stderr or res.stdout or "Pairing failed").strip()
                    self._chunk_queue.put(("notice", (err[:140], True)))
            except Exception as exc:
                self._chunk_queue.put(("notice", (str(exc)[:140], True)))

        threading.Thread(target=_worker, daemon=True).start()

    @Slot(str)
    def removeRemoteOrca(self, env_name: str) -> None:
        orca_bin = _find_orca_bin()
        clean_name = env_name.strip()
        if not orca_bin or not clean_name:
            return
        zh = self._is_zh

        def _worker() -> None:
            try:
                res = subprocess.run(
                    [orca_bin, "environment", "rm", clean_name],
                    capture_output=True,
                    text=True,
                    timeout=8.0,
                    check=False,
                )
                st = _discover_orca_state(preview_demo=False)
                self._chunk_queue.put(("orca_state", st))
                if res.returncode == 0:
                    msg = f"已移除远端环境 `{clean_name}`" if zh else f"Removed environment `{clean_name}`"
                    self._chunk_queue.put(("notice", (msg, False)))
                else:
                    err = (res.stderr or res.stdout or "Failed removing environment").strip()
                    self._chunk_queue.put(("notice", (err[:140], True)))
            except Exception as exc:
                self._chunk_queue.put(("notice", (str(exc)[:140], True)))

        threading.Thread(target=_worker, daemon=True).start()

    @Slot()
    def toggleContext(self) -> None:
        self._context_active = not self._context_active
        self.contextChanged.emit()

    @Slot()
    def refreshContext(self) -> None:
        self._context_label, self._context_snapshot = _fetch_context_summary()
        self._context_active = True
        self.contextChanged.emit()

    @Slot(str)
    def copyCode(self, code: str) -> None:
        cleaned = code.lstrip("$ ").strip() if code.startswith("$ ") else code.strip()
        if not cleaned:
            return
        cb = QGuiApplication.clipboard()
        if cb is not None:
            cb.setText(cleaned)
        if os.name == "posix" and shutil.which("wl-copy"):
            try:
                subprocess.Popen(["wl-copy", "--", cleaned], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            except OSError:
                pass
        self._copied_code = code
        self.copiedChanged.emit()
        self._copy_reset_timer.start()

    @Slot(str, result=bool)
    def sendPrompt(self, text: str) -> bool:
        prompt = text.strip()
        if not prompt or self._busy:
            return False
        backend = self._active_backend_dict()
        if not self._orca_available:
            self._set_notice("请先安装 Orca（orca-bin）" if self._is_zh else "Install Orca (orca-bin) first", True)
            return False
        if not backend:
            self._set_notice("请先在「管理 Bot」中创建一个 Orca Bot 或启动 Orca" if self._is_zh else "Create an Orca Bot or start Orca first", True)
            self.setViewMode("bots")
            return False

        self._last_user_prompt = prompt
        img_url = QUrl.fromLocalFile(self._attached_image).toString() if self._attached_image and Path(self._attached_image).is_file() else ""
        img_name = Path(self._attached_image).name if self._attached_image else ""
        self._messages.append({
            "role": "user", "text": prompt, "richText": "",
            "image": img_url, "imageName": img_name,
            "code": "", "codeStatus": "", "guardFile": "", "guardPatch": "", "guardStatus": "",
        })
        self._messages.append({
            "role": "assistant", "text": "", "richText": "",
            "image": "", "imageName": "",
            "code": "", "codeStatus": "", "guardFile": "", "guardPatch": "", "guardStatus": "",
        })
        self._busy = True
        self.messagesChanged.emit()
        self.busyChanged.emit()

        enriched = self._build_enriched_prompt(prompt)
        self._attached_image = ""
        self._attached_file = ""
        self._attached_ocr = ""
        self._attached_incident = ""
        zh = self._is_zh
        threading.Thread(target=self._dispatch_worker, args=(backend, enriched, zh), daemon=True).start()
        return True

    def _build_enriched_prompt(self, user_prompt: str) -> str:
        ctx_parts: list[str] = []
        if self._attached_file:
            ctx_parts.append(f"[Attached File] {self._attached_file}")
        if self._attached_image:
            ctx_parts.append(f"[Attached Screenshot] {self._attached_image}")
        if self._attached_ocr:
            ctx_parts.append(f"[OCR Text]\n{self._attached_ocr}")
        if self._attached_incident:
            ctx_parts.append(f"[System Incident]\n{self._attached_incident}")
        if self._context_active and self._context_snapshot:
            win = self._context_snapshot.get("active_window") or {}
            if win:
                ctx_parts.append(f"[Active Window] class={win.get('class','')} title={win.get('title','')}")
        if ctx_parts:
            return "\n".join(ctx_parts) + "\n\n" + user_prompt
        return user_prompt

    def _dispatch_worker(self, backend: dict[str, Any], enriched_prompt: str, zh: bool | None = None) -> None:
        is_zh = self._is_zh if zh is None else zh
        exe = _find_orca_bin()
        if not exe:
            msg = "未检测到 `orca`，请先安装 `orca-bin`。" if is_zh else "`orca` is not installed. Install `orca-bin` first."
            self._chunk_queue.put(("error", msg))
            return

        kind = str(backend.get("kind") or "orca-bot")
        if kind == "orca-bot":
            bot_name = str(backend.get("bot_name") or backend.get("name") or "").strip()
            bot_host = str(backend.get("bot_host") or "").strip()
            try:
                cmd = [exe, "orchestration", "send", "--to", f"bot:{bot_name}", enriched_prompt, "--json"]
                if bot_host:
                    cmd.extend(["--on", bot_host])
                res = subprocess.run(cmd, capture_output=True, text=True, timeout=120, check=False)
                out = (res.stdout or "").strip()
                err = (res.stderr or "").strip()
                if res.returncode == 0:
                    reply_text = ""
                    try:
                        data = json.loads(out)
                        r = data.get("result") or {}
                        reply_text = str(r.get("reply") or r.get("message") or r.get("text") or "").strip()
                    except Exception:
                        reply_text = out
                    if not reply_text:
                        reply_text = (
                            f"已发送至 Orca Bot `{bot_name}`，可点击右上角「在 Orca 打开」查看完整会话。"
                            if is_zh
                            else f"Delivered to Orca bot `{bot_name}`. Click 'Open in Orca' to follow the live thread."
                        )
                    self._chunk_queue.put(("chunk", reply_text))
                    self._chunk_queue.put(("done", ""))
                else:
                    self._chunk_queue.put(("error", err or out or f"Failed messaging Orca bot '{bot_name}'"))
            except Exception as exc:
                self._chunk_queue.put(("error", str(exc)))
            return

        agent_id = str(backend.get("agent_id") or "").strip()
        try:
            launch = subprocess.run(
                [exe, "agent", "launch", "--agent", agent_id, "--prompt", enriched_prompt, "--surface", "chat", "--json"],
                capture_output=True,
                text=True,
                timeout=30,
                check=False,
            )
            out = (launch.stdout or "").strip()
            err = (launch.stderr or "").strip()
            if launch.returncode != 0:
                self._chunk_queue.put(("error", err or out or f"Orca agent '{agent_id}' failed to launch"))
                return
            session_id = ""
            try:
                data = json.loads(out)
                r = data.get("result") or {}
                session_id = str(r.get("sessionId") or r.get("orcaSessionId") or (r.get("outcome") or {}).get("sessionId") or "")
            except Exception:
                pass
            if session_id:
                subprocess.run([exe, "agent", "wait", session_id], capture_output=True, text=True, timeout=120, check=False)
                read_res = subprocess.run([exe, "agent", "read", session_id], capture_output=True, text=True, timeout=15, check=False)
                reply = (read_res.stdout or "").strip()
                if reply:
                    self._chunk_queue.put(("chunk", reply))
                    self._chunk_queue.put(("done", ""))
                    return
            msg = (
                f"已在 Orca 中启动 `{backend['name']}` 处理该请求，可点击右上角「在 Orca 打开」查看实时输出。"
                if is_zh
                else f"Started `{backend['name']}` in Orca. Click 'Open in Orca' to view the live session."
            )
            self._chunk_queue.put(("chunk", msg))
            self._chunk_queue.put(("done", ""))
        except Exception as exc:
            self._chunk_queue.put(("error", str(exc)))

    @Slot(str)
    def openBotInOrca(self, bot_name: str) -> None:
        orca_bin = _find_orca_bin()
        if not orca_bin:
            self.installOrca()
            return
        cmd = [orca_bin, "open", "--new-window", "--bot", bot_name.strip()] if bot_name.strip() else [orca_bin, "open", "--new-window"]
        self._launch_orca_and_focus(cmd)

    @Slot(str)
    def openInOrca(self, draft_prompt: str = "") -> None:
        orca_bin = _find_orca_bin()
        if not orca_bin:
            self.installOrca()
            return
        backend = self._active_backend_dict() or {}
        kind = str(backend.get("kind") or "")
        prompt_text = (draft_prompt or "").strip() or self._last_user_prompt

        if kind == "orca-bot" and backend.get("bot_name"):
            cmd = [orca_bin, "open", "--new-window", "--bot", str(backend["bot_name"])]
            if backend.get("bot_host"):
                cmd.extend(["--host", str(backend["bot_host"])])
        elif kind == "orca-agent" and backend.get("agent_id") and prompt_text:
            cmd = [
                orca_bin, "agent", "launch",
                "--agent", str(backend["agent_id"]),
                "--prompt", prompt_text,
                "--surface", "chat",
                "--focus",
            ]
        else:
            cmd = [orca_bin, "open", "--new-window"]
        self._launch_orca_and_focus(cmd)

    def _launch_orca_and_focus(self, cmd: list[str]) -> None:
        try:
            subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        except OSError as exc:
            self._set_notice(str(exc), True)
            return
        if os.name != "nt" and shutil.which("hyprctl"):
            subprocess.Popen(
                [
                    "sh", "-c",
                    'sleep 0.25 && out=$(hyprctl dispatch \'hl.dsp.focus({ window = "class:^(?i).*orca.*$" })\' 2>/dev/null); [ "$out" = "ok" ] || hyprctl dispatch focuswindow \'class:^(?i).*orca.*$\' >/dev/null 2>&1 || true',
                ],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )


def main() -> int:
    parser = argparse.ArgumentParser(description="NukaOS Pure Orca Liquid-Glass AI Drawer")
    parser.add_argument("--image", default="")
    parser.add_argument("--file", default="")
    parser.add_argument("--ocr", default="")
    parser.add_argument("--incident", default="")
    parser.add_argument("--prompt", default="")
    parser.add_argument("--theme", choices=["dark", "light"], default=None)
    parser.add_argument("--lang", choices=["en", "zh"], default=None)
    parser.add_argument("--standalone", action="store_true", help="Bypass nuka-overlayd and launch standalone")
    parser.add_argument("--preview-demo", action="store_true", help="Render with sample Orca Bot state")
    args = parser.parse_args()

    app = QGuiApplication(sys.argv)
    app.setDesktopFileName("nuka-ai-drawer")
    ui_font, mono_font = _resolve_fonts()
    app.setFont(QFont(ui_font, 10))

    bridge = AiDrawerBridge(
        ui_font, mono_font,
        theme_override=args.theme,
        lang_override=args.lang,
        initial_image=args.image,
        initial_file=args.file,
        initial_ocr=args.ocr,
        initial_incident=args.incident,
        initial_prompt=args.prompt,
        preview_demo=args.preview_demo,
    )
    engine = QQmlApplicationEngine()
    engine.rootContext().setContextProperty("aiBridge", bridge)
    engine.load(QUrl.fromLocalFile(str(SCRIPT_DIR / "qml" / "Main.qml")))
    if not engine.rootObjects():
        return 1
    return app.exec()


if __name__ == "__main__":
    raise SystemExit(main())
