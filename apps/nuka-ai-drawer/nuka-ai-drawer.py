#!/usr/bin/env python3
"""NukaOS v2.0 Native Liquid-Glass AI Quick Drawer (Standard ACP + Orca Headless Bridge).

Talks directly to:
  1. Any standard ACP (Agent Client Protocol, JSON-RPC 2.0 over stdio) personal agent:
     - OpenCode (`opencode acp`)
     - Goose (`goose acp`)
     - Gemini CLI (`gemini --acp`)
     - Claude Code (`claude-agent-acp`)
     - Codex CLI (`codex-acp`)
  2. Orca Headless CLI / user-configured local endpoint (`orca`), plus 1-click "Open in Orca" handoff.

Automatically injects live `nuka-contextd` active window context, supports screenshot/OCR/file/incident
attachments, routes ACP `session/request_permission` callbacks directly into `nuka-approval-ui`,
and plays `nuka-sound ai-done` on completion.
"""

from __future__ import annotations

import argparse
import html
import json
import os
from pathlib import Path
import queue
import re
import shutil
import socket
import subprocess
import sys
import threading
from typing import Any


def _try_overlayd_fast_path(argv: list[str]) -> int | None:
    if "--standalone" in argv or "-h" in argv or "--help" in argv or not hasattr(socket, "AF_UNIX"):
        return None
    xdg = os.environ.get("XDG_RUNTIME_DIR") or (f"/run/user/{os.getuid()}" if hasattr(os, "getuid") else "")
    sock_path = os.environ.get("NUKA_OVERLAYD_SOCK") or (os.path.join(xdg, "nuka", "overlayd.sock") if xdg else "")
    if not sock_path or not os.path.exists(sock_path):
        return None
    p = argparse.ArgumentParser(add_help=False)
    p.add_argument("--image", default="")
    p.add_argument("--file", default="")
    p.add_argument("--ocr", default="")
    p.add_argument("--incident", default="")
    p.add_argument("--prompt", default="")
    p.add_argument("--theme", choices=["dark", "light"], default=None)
    p.add_argument("--lang", choices=["en", "zh"], default=None)
    ns, _ = p.parse_known_args(argv)
    payload = {
        "overlay": "aidrawer",
        "prompt": ns.prompt,
        "image": str(Path(ns.image).expanduser().resolve()) if ns.image else "",
        "file": str(Path(ns.file).expanduser().resolve()) if ns.file else "",
        "ocr": ns.ocr,
        "incident": ns.incident,
        "theme": ns.theme,
        "lang": ns.lang,
    }
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
            s.settimeout(2.0)
            s.connect(sock_path)
            s.sendall((json.dumps(payload, ensure_ascii=False) + "\n").encode("utf-8"))
            buf = bytearray()
            while b"\n" not in buf:
                chunk = s.recv(4096)
                if not chunk:
                    break
                buf.extend(chunk)
        resp = json.loads(buf.split(b"\n", 1)[0].decode("utf-8")) if buf else {}
        return 0 if isinstance(resp, dict) and resp.get("ok") else None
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

ACP_BACKENDS: list[dict[str, Any]] = [
    {"id": "orca-headless", "name": "Orca", "tag": "Headless", "label": "Orca · Headless", "kind": "orca", "cmd": ["orca"]},
    {"id": "opencode", "name": "OpenCode", "tag": "ACP", "label": "OpenCode · ACP", "kind": "acp", "cmd": ["opencode", "acp"]},
    {"id": "goose", "name": "Goose", "tag": "ACP", "label": "Goose · ACP", "kind": "acp", "cmd": ["goose", "acp"]},
    {"id": "gemini", "name": "Gemini", "tag": "ACP", "label": "Gemini · ACP", "kind": "acp", "cmd": ["gemini", "--acp"]},
    {"id": "claude", "name": "Claude", "tag": "ACP", "label": "Claude · ACP", "kind": "acp", "cmd": ["claude-agent-acp"]},
    {"id": "codex", "name": "Codex", "tag": "ACP", "label": "Codex · ACP", "kind": "acp", "cmd": ["codex-acp"]},
]

_INLINE_CODE_RE = re.compile(r"`([^`]+)`")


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


def _discover_backends() -> list[dict[str, Any]]:
    found: list[dict[str, Any]] = []
    for item in ACP_BACKENDS:
        entry = dict(item)
        entry["installed"] = shutil.which(item["cmd"][0]) is not None
        found.append(entry)
    return found


def _fetch_context_summary() -> tuple[str, dict[str, Any]]:
    cli = shutil.which("nuka-contextd")
    if cli:
        try:
            res = subprocess.run([cli, "snapshot", "--json"], capture_output=True, text=True, timeout=1.5, check=False)
            if res.returncode == 0 and res.stdout.strip():
                snap = json.loads(res.stdout)
                win = snap.get("active_window") or {}
                cls = win.get("class") or win.get("title") or "Active Window"
                return str(cls), snap
        except Exception:
            pass
    return "Active Window", {}


class AcpStdioWorker:
    """Minimal standard ACP (Agent Client Protocol) JSON-RPC 2.0 over stdio runner."""

    def __init__(self, cmd: list[str], cwd: str) -> None:
        self._cmd = cmd
        self._cwd = cwd
        self._req_id = 0

    def _next_id(self) -> int:
        self._req_id += 1
        return self._req_id

    def run_prompt(
        self,
        prompt_text: str,
        on_chunk: Any,
        on_done: Any,
        on_error: Any,
    ) -> None:
        try:
            proc = subprocess.Popen(
                self._cmd,
                stdin=subprocess.PIPE,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                text=True,
                bufsize=1,
            )
        except Exception as exc:
            on_error(str(exc))
            return

        assert proc.stdin and proc.stdout

        def send(msg: dict[str, Any]) -> None:
            proc.stdin.write(json.dumps(msg) + "\n")
            proc.stdin.flush()

        try:
            init_id = self._next_id()
            send({
                "jsonrpc": "2.0",
                "id": init_id,
                "method": "initialize",
                "params": {"protocolVersion": 1, "clientCapabilities": {"fs": {"readTextFile": True}}},
            })

            session_id = ""
            prompt_req_id = -1
            mcp_bin = shutil.which("nuka-mcp")
            mcp_servers = [{"name": "nuka-os", "command": mcp_bin, "args": []}] if mcp_bin else []

            for raw_line in proc.stdout:
                line = raw_line.strip()
                if not line:
                    continue
                try:
                    msg = json.loads(line)
                except json.JSONDecodeError:
                    continue

                if "id" in msg and "method" not in msg:
                    rid = msg["id"]
                    if rid == init_id:
                        new_id = self._next_id()
                        send({
                            "jsonrpc": "2.0",
                            "id": new_id,
                            "method": "session/new",
                            "params": {"cwd": self._cwd, "mcpServers": mcp_servers},
                        })
                    elif not session_id and "result" in msg:
                        session_id = str(msg["result"].get("sessionId", ""))
                        if session_id:
                            prompt_req_id = self._next_id()
                            send({
                                "jsonrpc": "2.0",
                                "id": prompt_req_id,
                                "method": "session/prompt",
                                "params": {
                                    "sessionId": session_id,
                                    "prompt": [{"type": "text", "text": prompt_text}],
                                },
                            })
                    elif rid == prompt_req_id:
                        break
                    continue

                method = msg.get("method", "")
                params = msg.get("params") or {}
                if method == "session/update":
                    upd = params.get("update") or {}
                    if upd.get("sessionUpdate") == "agent_message_chunk":
                        content = upd.get("content") or {}
                        if content.get("type") == "text":
                            on_chunk(str(content.get("text", "")))
                elif method == "session/request_permission":
                    approved = self._request_nuka_approval(params)
                    outcome = {"outcome": "selected", "optionId": "allow_once"} if approved else {"outcome": "cancelled"}
                    send({"jsonrpc": "2.0", "id": msg.get("id"), "result": {"outcome": outcome}})

            on_done()
        except Exception as exc:
            on_error(str(exc))
        finally:
            try:
                proc.terminate()
            except Exception:
                pass

    @staticmethod
    def _request_nuka_approval(params: dict[str, Any]) -> bool:
        tool = params.get("toolCall") or {}
        req = {
            "tier": "tier1",
            "source": "ACP Agent",
            "action": str(tool.get("title") or tool.get("name") or "Execute tool action"),
            "guard": "Human-in-the-Loop Audit",
            "diff": json.dumps(tool.get("rawInput", {}), ensure_ascii=False)[:240],
            "require_auth": False,
        }
        ui_bin = shutil.which("nuka-approval-ui")
        cmd = [ui_bin] if ui_bin else [sys.executable, str(REPO_ROOT / "apps" / "nuka-approval-ui" / "nuka-approval-ui.py")]
        try:
            res = subprocess.run([*cmd, "--request-json", json.dumps(req)], capture_output=True, text=True, timeout=65, check=False)
            return res.returncode == 0
        except Exception:
            return False


class AiDrawerBridge(QObject):
    themeChanged = Signal()
    messagesChanged = Signal()
    backendChanged = Signal()
    busyChanged = Signal()
    contextChanged = Signal()
    copiedChanged = Signal()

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

        self._backends = _discover_backends()
        preferred = next((b["id"] for b in self._backends if b["installed"]), "opencode")
        self._active_backend = preferred
        self._context_label, self._context_snapshot = _fetch_context_summary()
        self._context_active = True
        self._attached_image = initial_image
        self._attached_file = initial_file
        self._attached_ocr = initial_ocr
        self._attached_incident = initial_incident
        self._busy = False
        self._copied_code = ""
        self._messages: list[dict[str, Any]] = []
        self._chunk_queue: queue.Queue[tuple[str, str]] = queue.Queue()

        if preview_demo:
            self._active_backend = "opencode"
            self._context_label = "当前窗口" if self._is_zh else "Active Window"
            self._messages = [
                {
                    "role": "user",
                    "text": "端口 7890 连接被拒绝 — 怎么回事？" if self._is_zh else "Port 7890 connection refused — why?",
                    "richText": "",
                    "image": QUrl.fromLocalFile(str(REPO_ROOT / "assets" / "wallpapers" / "nuka-obsidian.jpg")).toString(),
                    "imageName": "capture.png",
                    "code": "",
                    "codeStatus": "",
                    "guardFile": "",
                    "guardPatch": "",
                    "guardStatus": "",
                },
                {
                    "role": "assistant",
                    "text": (
                        "`nuka_proxy` 规则表阻断了本地 7890 端口，已生成放行补丁待审批。"
                        if self._is_zh
                        else "An nftables drop rule in `nuka_proxy` is blocking local port 7890. I prepared a guarded allow rule for approval."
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
        elif initial_prompt:
            QTimer.singleShot(120, lambda: self.sendPrompt(initial_prompt))

        self._poll_timer = QTimer(self)
        self._poll_timer.setInterval(45)
        self._poll_timer.timeout.connect(self._drain_chunks)
        self._poll_timer.start()

        self._copy_reset_timer = QTimer(self)
        self._copy_reset_timer.setSingleShot(True)
        self._copy_reset_timer.setInterval(1500)
        self._copy_reset_timer.timeout.connect(self._clear_copied)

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

    def _rebuild_rich_text(self) -> None:
        for msg in self._messages:
            if msg.get("role") == "assistant":
                msg["richText"] = _format_rich_prose(str(msg.get("text") or ""), self._is_dark, self._mono_font)

    def _clear_copied(self) -> None:
        if self._copied_code:
            self._copied_code = ""
            self.copiedChanged.emit()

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
                    self._messages[-1]["text"] += payload
                else:
                    self._messages.append({
                        "role": "assistant", "text": payload, "richText": "",
                        "image": "", "imageName": "", "code": "", "codeStatus": "",
                        "guardFile": "", "guardPatch": "", "guardStatus": "",
                    })
                changed = True
            elif kind == "done":
                self._busy = False
                self.busyChanged.emit()
                if os.name != "nt" and shutil.which("nuka-sound"):
                    subprocess.Popen(["nuka-sound", "ai-done"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            elif kind == "error":
                self._busy = False
                self._messages.append({
                    "role": "assistant", "text": payload, "richText": "",
                    "image": "", "imageName": "", "code": "", "codeStatus": "",
                    "guardFile": "", "guardPatch": "", "guardStatus": "",
                })
                changed = True
                self.busyChanged.emit()
        if changed:
            self._rebuild_rich_text()
            self.messagesChanged.emit()

    def _active_backend_dict(self) -> dict[str, Any]:
        for b in self._backends:
            if b["id"] == self._active_backend:
                return b
        return self._backends[1] if len(self._backends) > 1 else self._backends[0]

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

    @Property(str, notify=backendChanged)
    def activeBackend(self) -> str:
        return self._active_backend

    @Property(str, notify=backendChanged)
    def activeBackendName(self) -> str:
        return str(self._active_backend_dict().get("name", "OpenCode"))

    @Property(str, notify=backendChanged)
    def activeBackendTag(self) -> str:
        return str(self._active_backend_dict().get("tag", "ACP"))

    @Property(str, notify=backendChanged)
    def activeBackendLabel(self) -> str:
        return str(self._active_backend_dict().get("label", "OpenCode · ACP"))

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

    # ── Refined Liquid-Glass Palette (Zero Tacky Yellow) ───────────────────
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

    @Slot()
    def cycleBackend(self) -> None:
        ids = [b["id"] for b in self._backends]
        idx = (ids.index(self._active_backend) + 1) % len(ids) if self._active_backend in ids else 0
        self._active_backend = ids[idx]
        self.backendChanged.emit()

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
                subprocess.Popen(
                    ["wl-copy", cleaned],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                )
            except OSError:
                pass
        self._copied_code = code
        self.copiedChanged.emit()
        self._copy_reset_timer.start()

    @Slot(str)
    def sendPrompt(self, text: str) -> None:
        prompt = text.strip()
        if not prompt or self._busy:
            return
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
        backend = self._active_backend_dict()
        threading.Thread(target=self._dispatch_worker, args=(backend, enriched), daemon=True).start()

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

    def _dispatch_worker(self, backend: dict[str, Any], enriched_prompt: str) -> None:
        exe = shutil.which(backend["cmd"][0])
        if not exe:
            msg = (
                f"未检测到 `{backend['cmd'][0]}`，安装后即可通过标准 ACP / 无头模式直连（也可点击左上角切换 Agent）。"
                if self._is_zh
                else f"`{backend['cmd'][0]}` not found on PATH. Install it or click the top-left switcher to choose another ACP backend."
            )
            self._chunk_queue.put(("error", msg))
            return

        if backend["kind"] == "orca":
            try:
                res = subprocess.run(
                    [exe, "run", "--headless", enriched_prompt],
                    capture_output=True, text=True, timeout=120, check=False,
                )
                out = (res.stdout or res.stderr or "").strip()
                self._chunk_queue.put(("chunk", out or "Orca headless completed."))
                self._chunk_queue.put(("done", ""))
            except Exception as exc:
                self._chunk_queue.put(("error", str(exc)))
            return

        worker = AcpStdioWorker([exe, *backend["cmd"][1:]], cwd=str(Path.home()))
        worker.run_prompt(
            enriched_prompt,
            on_chunk=lambda c: self._chunk_queue.put(("chunk", c)),
            on_done=lambda: self._chunk_queue.put(("done", "")),
            on_error=lambda e: self._chunk_queue.put(("error", f"ACP error: {e}")),
        )

    @Slot()
    def openInOrca(self) -> None:
        orca_bin = shutil.which("orca")
        if orca_bin:
            subprocess.Popen([orca_bin], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        elif shutil.which("hyprctl"):
            subprocess.Popen(
                ["hyprctl", "dispatch", "togglespecialworkspace", "orca"],
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
            )


def main() -> int:
    parser = argparse.ArgumentParser(description="NukaOS Liquid-Glass ACP & Orca Headless AI Drawer")
    parser.add_argument("--image", default="")
    parser.add_argument("--file", default="")
    parser.add_argument("--ocr", default="")
    parser.add_argument("--incident", default="")
    parser.add_argument("--prompt", default="")
    parser.add_argument("--theme", choices=["dark", "light"], default=None)
    parser.add_argument("--lang", choices=["en", "zh"], default=None)
    parser.add_argument("--standalone", action="store_true", help="Bypass nuka-overlayd and launch standalone")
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
    )
    engine = QQmlApplicationEngine()
    engine.rootContext().setContextProperty("aiBridge", bridge)
    engine.load(QUrl.fromLocalFile(str(SCRIPT_DIR / "qml" / "Main.qml")))
    if not engine.rootObjects():
        return 1
    return app.exec()


if __name__ == "__main__":
    raise SystemExit(main())
