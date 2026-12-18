#!/usr/bin/env python3
"""Ultra-fast stdlib-only UDS client helper for NukaOS `nuka-overlayd`.

Imports ONLY Python standard library modules (`argparse`, `json`, `os`, `pathlib`,
`socket`, `sys`, `typing`) so CLI overlay wrappers achieve <15ms round-trip latency
without ever importing PySide6 when `nuka-overlayd` is running.
"""

from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import socket
import sys
from typing import Any


def default_socket_path() -> str:
    """Return the runtime socket path for `nuka-overlayd`."""
    override = os.environ.get("NUKA_OVERLAYD_SOCK", "").strip()
    if override:
        return override
    xdg = os.environ.get("XDG_RUNTIME_DIR", "").strip()
    if not xdg and hasattr(os, "getuid"):
        xdg = f"/run/user/{os.getuid()}"
    if xdg:
        return str(Path(xdg) / "nuka" / "overlayd.sock")
    return "nuka-overlayd"


def _recv_json_line(sock: socket.socket) -> dict[str, Any] | None:
    buf = bytearray()
    while True:
        chunk = sock.recv(4096)
        if not chunk:
            break
        buf.extend(chunk)
        if b"\n" in chunk:
            break
    if not buf:
        return None
    first_line = buf.split(b"\n", 1)[0].decode("utf-8", errors="replace").strip()
    if not first_line:
        return None
    parsed = json.loads(first_line)
    return parsed if isinstance(parsed, dict) else None


def send_request(
    payload: dict[str, Any],
    socket_path: str | None = None,
    timeout: float = 2.0,
) -> dict[str, Any] | None:
    """Send a newline-delimited JSON request to `nuka-overlayd` over UDS.

    Returns the decoded JSON reply dict on success, or `None` if Unix sockets are
    unavailable, the daemon socket does not exist, or the connection fails.
    """
    if not hasattr(socket, "AF_UNIX"):
        return None
    path = socket_path or default_socket_path()
    if not path or not os.path.exists(path):
        return None
    raw = (json.dumps(payload, ensure_ascii=False) + "\n").encode("utf-8")
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as sock:
            sock.settimeout(timeout)
            sock.connect(path)
            sock.sendall(raw)
            return _recv_json_line(sock)
    except (OSError, ValueError, json.JSONDecodeError):
        return None


def is_daemon_running(socket_path: str | None = None) -> bool:
    """Return True if `nuka-overlayd` responds to a `ping` request."""
    resp = send_request({"overlay": "ping"}, socket_path=socket_path, timeout=0.5)
    return bool(resp and resp.get("ok") is True)


def _cli(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="NukaOS Overlay Daemon UDS Client")
    parser.add_argument("--socket", default=None, help="Override overlayd socket path")
    sub = parser.add_subparsers(dest="cmd", required=True)

    sub.add_parser("ping", help="Check daemon liveness and pre-warmed overlays")

    ql = sub.add_parser("quicklook", help="Show Quick Look for a file")
    ql.add_argument("file", help="File or directory path")
    ql.add_argument("--theme", choices=["dark", "light"], default=None)
    ql.add_argument("--lang", default=None)

    sb = sub.add_parser("shotbar", help="Show Smart Screenshot Action Bar")
    sb.add_argument("image", nargs="?", default="", help="Screenshot PNG path")
    sb.add_argument("--theme", choices=["dark", "light"], default=None)
    sb.add_argument("--lang", default=None)

    ai = sub.add_parser("aidrawer", help="Show AI Quick Drawer")
    ai.add_argument("--prompt", default="")
    ai.add_argument("--image", default="")
    ai.add_argument("--file", default="")
    ai.add_argument("--ocr", default="")
    ai.add_argument("--incident", default="")
    ai.add_argument("--theme", choices=["dark", "light"], default=None)
    ai.add_argument("--lang", default=None)

    ap = sub.add_parser("approval", help="Show synchronous Approval Card")
    ap.add_argument("--request-json", default="{}")
    ap.add_argument("--theme", choices=["dark", "light"], default=None)
    ap.add_argument("--lang", default=None)

    args = parser.parse_args(argv)
    timeout = 2.0
    if args.cmd == "ping":
        payload: dict[str, Any] = {"overlay": "ping"}
    elif args.cmd == "quicklook":
        payload = {
            "overlay": "quicklook",
            "file": str(Path(args.file).expanduser().resolve()),
            "theme": args.theme,
            "lang": args.lang,
        }
    elif args.cmd == "shotbar":
        payload = {
            "overlay": "shotbar",
            "image": str(Path(args.image).expanduser().resolve()) if args.image else "",
            "theme": args.theme,
            "lang": args.lang,
        }
    elif args.cmd == "aidrawer":
        payload = {
            "overlay": "aidrawer",
            "prompt": args.prompt,
            "image": str(Path(args.image).expanduser().resolve()) if args.image else "",
            "file": str(Path(args.file).expanduser().resolve()) if args.file else "",
            "ocr": args.ocr,
            "incident": args.incident,
            "theme": args.theme,
            "lang": args.lang,
        }
    else:
        try:
            req = json.loads(args.request_json) if args.request_json else {}
        except json.JSONDecodeError as exc:
            print(json.dumps({"approved": False, "reason": f"invalid_json: {exc}"}))
            return 2
        payload = {
            "overlay": "approval",
            "request": req,
            "theme": args.theme,
            "lang": args.lang,
        }
        timeout = max(120.0, float(req.get("timeout_secs", 60)) + 15.0)

    resp = send_request(payload, socket_path=args.socket, timeout=timeout)
    if resp is None:
        print(json.dumps({"ok": False, "error": "overlayd unavailable"}), file=sys.stderr)
        return 1
    print(json.dumps(resp, ensure_ascii=False))
    if args.cmd == "approval":
        return 0 if resp.get("approved") else 1
    return 0 if resp.get("ok") else 1


if __name__ == "__main__":
    raise SystemExit(_cli())
