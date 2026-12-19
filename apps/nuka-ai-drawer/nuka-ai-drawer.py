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
    {"id": "acp:opencode", "name": "OpenCode", "tag": "ACP", "label": "OpenCode · ACP", "description": "Direct local ACP", "kind": "acp", "cmd": ["opencode", "acp"]},
    {"id": "acp:goose", "name": "Goose", "tag": "ACP", "label": "Goose · ACP", "description": "Direct local ACP", "kind": "acp", "cmd": ["goose", "acp"]},
    {"id": "acp:gemini", "name": "Gemini", "tag": "ACP", "label": "Gemini · ACP", "description": "Direct local ACP", "kind": "acp", "cmd": ["gemini", "--acp"]},
    {"id": "acp:claude", "name": "Claude", "tag": "ACP", "label": "Claude · ACP", "description": "Direct local ACP", "kind": "acp", "cmd": ["claude-agent-acp"]},
    {"id": "acp:codex", "name": "Codex", "tag": "ACP", "label": "Codex · ACP", "description": "Direct local ACP", "kind": "acp", "cmd": ["codex-acp"]},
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


def _discover_orca_bots(orca_bin: str | None) -> list[dict[str, Any]]:
    """Discover bots configured in Orca (`orca bot list --json` + local `~/.orca/bots/<name>`)."""
    bots_by_name: dict[str, dict[str, Any]] = {}

    # 1. Live query via `orca bot list --json`
    if orca_bin:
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

    # 2. Local `~/.orca/bots/<name>` directory fallback (instant even before Orca daemon warms up)
    bots_dir = Path.home() / ".orca" / "bots"
    if bots_dir.is_dir():
        try:
            for child in sorted(bots_dir.iterdir(), key=lambda p: p.name.lower()):
                if not child.is_dir() or child.name.startswith("."):
                    continue
                name = child.name
                if name in bots_by_name:
                    if not bots_by_name[name].get("description"):
                        bots_by_name[name]["description"] = _read_soul_summary(child / "SOUL.md")
                    continue
                bots_by_name[name] = {
                    "id": f"orca-bot:{name}",
                    "name": name,
                    "tag": "Orca Bot",
                    "label": f"{name} · Orca Bot",
                    "description": _read_soul_summary(child / "SOUL.md"),
                    "kind": "orca-bot",
                    "bot_name": name,
                    "bot_host": "",
                    "installed": bool(orca_bin),
                    "cmd": [orca_bin or "orca"],
                }
        except OSError:
            pass

    return list(bots_by_name.values())


def _discover_orca_agents(orca_bin: str | None) -> list[dict[str, Any]]:
    """Discover agents enabled in Orca Settings (`orca agent installed --json`)."""
    if not orca_bin:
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
                    "tag": "Orca · Default" if is_default else "Orca",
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
    # Put default Orca agent first among Orca agents
    agents.sort(key=lambda a: (0 if a.get("is_default") else 1, a["name"].lower()))
    return agents


def _discover_backends(preview_demo: bool = False) -> list[dict[str, Any]]:
    if preview_demo:
        return [
            {
                "id": "orca-bot:ops-assistant",
                "name": "ops-assistant",
                "tag": "Orca Bot",
                "label": "ops-assistant · Orca Bot",
                "description": "Linux workstation diagnostics & guarded ops",
                "kind": "orca-bot",
                "bot_name": "ops-assistant",
                "bot_host": "",
                "installed": True,
                "cmd": ["orca"],
            },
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
            },
            {
                "id": "orca-agent:claude",
                "name": "Claude",
                "tag": "Orca",
                "label": "Claude · Orca",
                "description": "Configured in Orca",
                "kind": "orca-agent",
                "agent_id": "claude",
                "is_default": False,
                "installed": True,
                "cmd": ["orca"],
            },
            {
                "id": "acp:opencode",
                "name": "OpenCode",
                "tag": "ACP",
                "label": "OpenCode · ACP",
                "description": "Direct local ACP",
                "kind": "acp",
                "installed": True,
                "cmd": ["opencode", "acp"],
            },
        ]

    orca_bin = shutil.which("orca")
    found: list[dict[str, Any]] = []
    # 1. User's configured Orca bots first
    found.extend(_discover_orca_bots(orca_bin))
    # 2. User's configured Orca agents
    found.extend(_discover_orca_agents(orca_bin))
    # 3. Direct local ACP binaries (installed first, fallback list if nothing configured)
    acp_entries: list[dict[str, Any]] = []
    for item in ACP_BACKENDS:
        entry = dict(item)
        entry["installed"] = shutil.which(item["cmd"][0]) is not None
        acp_entries.append(entry)

    if found:
        # Only append actually-installed local ACP agents alongside Orca bots/agents
        found.extend([e for e in acp_entries if e["installed"]])
    else:
        found.extend(acp_entries)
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
                stderr=subprocess.DEVNULL,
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
                    if "error" in msg and msg["error"] is not None:
                        err_obj = msg["error"]
                        err_msg = err_obj.get("message") if isinstance(err_obj, dict) else str(err_obj)
                        on_error(str(err_msg or "ACP request failed"))
                        return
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
                if proc.stdin:
                    proc.stdin.close()
            except Exception:
                pass
            try:
                proc.terminate()
                proc.wait(timeout=2.0)
            except Exception:
                try:
                    proc.kill()
                    proc.wait(timeout=1.0)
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

        self._orca_available = bool(preview_demo or shutil.which("orca"))
        self._backends = _discover_backends(preview_demo=preview_demo)
        preferred = next(
            (b["id"] for b in self._backends if b.get("installed") and b.get("kind") == "orca-bot"),
            next(
                (b["id"] for b in self._backends if b.get("installed") and b.get("is_default")),
                next(
                    (b["id"] for b in self._backends if b.get("installed")),
                    self._backends[0]["id"] if self._backends else "acp:opencode",
                ),
            ),
        )
        self._active_backend = preferred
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
        self._chunk_queue: queue.Queue[tuple[str, str]] = queue.Queue()

        if preview_demo:
            self._active_backend = "orca-bot:ops-assistant"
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
            elif kind == "backends":
                self.backendChanged.emit()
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
        return self._backends[0] if self._backends else {
            "id": "acp:opencode",
            "name": "OpenCode",
            "tag": "ACP",
            "label": "OpenCode · ACP",
            "kind": "acp",
            "installed": False,
            "cmd": ["opencode", "acp"],
        }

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

    @Property(bool, notify=backendChanged)
    def activeBackendReady(self) -> bool:
        return bool(self._active_backend_dict().get("installed", False))

    @Property(bool, notify=backendChanged)
    def orcaAvailable(self) -> bool:
        return self._orca_available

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

    @Slot()
    def cycleBackend(self) -> None:
        ids = [b["id"] for b in self._backends]
        if not ids:
            return
        idx = (ids.index(self._active_backend) + 1) % len(ids) if self._active_backend in ids else 0
        self._active_backend = ids[idx]
        self.backendChanged.emit()

    @Slot(str)
    def selectBackend(self, backend_id: str) -> None:
        if any(b["id"] == backend_id for b in self._backends) and backend_id != self._active_backend:
            self._active_backend = backend_id
            self.backendChanged.emit()

    @Slot()
    def refreshBackends(self) -> None:
        def _worker() -> None:
            discovered = _discover_backends(preview_demo=False)
            if discovered:
                self._backends = discovered
                self._orca_available = shutil.which("orca") is not None
                if not any(b["id"] == self._active_backend for b in self._backends):
                    self._active_backend = self._backends[0]["id"]
                self._chunk_queue.put(("backends", ""))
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
        # Consume one-shot attachments after embedding into this prompt so follow-ups do not re-attach stale context
        self._attached_image = ""
        self._attached_file = ""
        self._attached_ocr = ""
        self._attached_incident = ""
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
        kind = str(backend.get("kind") or "acp")
        exe = shutil.which(backend["cmd"][0])
        if not exe:
            msg = (
                f"未检测到 `{backend['cmd'][0]}`，安装并配置后即可在左上角下拉框选择并直连。"
                if self._is_zh
                else f"`{backend['cmd'][0]}` was not found on PATH. Install it or choose another bot/agent from the top-left dropdown."
            )
            self._chunk_queue.put(("error", msg))
            return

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
                            if self._is_zh
                            else f"Delivered to Orca bot `{bot_name}`. Click 'Open in Orca' to follow the live thread."
                        )
                    self._chunk_queue.put(("chunk", reply_text))
                    self._chunk_queue.put(("done", ""))
                else:
                    self._chunk_queue.put(("error", err or out or f"Failed messaging Orca bot '{bot_name}'"))
            except Exception as exc:
                self._chunk_queue.put(("error", str(exc)))
            return

        if kind == "orca-agent":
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
                    if self._is_zh
                    else f"Started `{backend['name']}` in Orca. Click 'Open in Orca' to view the live session."
                )
                self._chunk_queue.put(("chunk", msg))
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

    @Slot(str)
    def openInOrca(self, draft_prompt: str = "") -> None:
        orca_bin = shutil.which("orca")
        if not orca_bin:
            msg = (
                "未在本机检测到 `orca` 客户端，请先安装 Orca 后再使用此快捷跳转。"
                if self._is_zh
                else "`orca` is not installed on this system."
            )
            self._chunk_queue.put(("error", msg))
            return

        backend = self._active_backend_dict()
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

        try:
            subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        except OSError as exc:
            self._chunk_queue.put(("error", str(exc)))
            return

        # Also focus Orca on Hyprland so the desktop window comes forward immediately
        if os.name != "nt" and shutil.which("hyprctl"):
            subprocess.Popen(
                ["sh", "-c", "sleep 0.25 && hyprctl dispatch focuswindow 'class:^(?i).*orca.*$' >/dev/null 2>&1 || true"],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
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
