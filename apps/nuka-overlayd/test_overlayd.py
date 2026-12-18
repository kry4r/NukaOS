#!/usr/bin/env python3
"""Automated offscreen self-test for NukaOS v2.1 `nuka-overlayd`.

Runs cleanly under `QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software` on both
Windows (QLocalServer named pipe) and Linux (QLocalServer Unix domain socket):
  1. Pre-warms all 4 overlay QML trees in one shared `QQmlEngine` with ZERO QML warnings.
  2. Exercises `ping`, `quicklook`, `shotbar`, `aidrawer`, and synchronous `approval`
     (Allow w/ password, Deny, Tier 1 confirm, and window-close dismissal) + hide-on-dismiss.
  3. Verifies `client.py` imports ZERO PySide6 modules and handles fallback cleanly.
  4. Runs all 4 existing `render_preview.py` scripts and asserts ZERO QML warnings.
"""

from __future__ import annotations

import argparse
import importlib.util
import json
import os
from pathlib import Path
import socket
import subprocess
import sys
import tempfile
import time
from typing import Any

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
os.environ.setdefault("QT_QUICK_BACKEND", "software")
os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")
if os.name == "nt":
    os.environ.setdefault("QT_QPA_FONTDIR", r"C:\Windows\Fonts")

from PySide6.QtCore import QCoreApplication, QEventLoop, QTimer  # noqa: E402
from PySide6.QtGui import QGuiApplication  # noqa: E402
from PySide6.QtNetwork import QLocalSocket  # noqa: E402

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parent.parent


def _load_module(name: str, path: Path):
    spec = importlib.util.spec_from_file_location(name, path)
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    sys.modules[name] = mod
    spec.loader.exec_module(mod)
    return mod


def _pump(ms: int = 30) -> None:
    loop = QEventLoop()
    QTimer.singleShot(ms, loop.quit)
    loop.exec()


def _ipc_roundtrip(server_name: str, payload: dict[str, Any], timeout_ms: int = 3000) -> tuple[dict[str, Any], float]:
    """Send one newline-delimited JSON request over `QLocalSocket` while pumping Qt's event loop."""
    t0 = time.perf_counter()
    sock = QLocalSocket()
    buf = bytearray()
    result: dict[str, Any] = {}
    done = False
    loop = QEventLoop()

    def on_ready() -> None:
        nonlocal done
        buf.extend(bytes(sock.readAll()))
        if b"\n" in buf:
            line = bytes(buf.split(b"\n", 1)[0]).decode("utf-8")
            result.update(json.loads(line))
            done = True
            loop.quit()

    def on_disc() -> None:
        nonlocal done
        if not done and buf:
            line = bytes(buf.split(b"\n", 1)[0]).decode("utf-8").strip()
            if line:
                result.update(json.loads(line))
        done = True
        loop.quit()

    sock.readyRead.connect(on_ready)
    sock.disconnected.connect(on_disc)
    sock.connectToServer(server_name)
    if not sock.waitForConnected(timeout_ms):
        raise AssertionError(f"QLocalSocket failed connecting to '{server_name}': {sock.errorString()}")
    sock.write((json.dumps(payload, ensure_ascii=False) + "\n").encode("utf-8"))
    sock.flush()

    timer = QTimer()
    timer.setSingleShot(True)
    timer.timeout.connect(loop.quit)
    timer.start(timeout_ms)
    if not done:
        loop.exec()
    timer.stop()
    elapsed_ms = (time.perf_counter() - t0) * 1000.0
    sock.close()
    sock.deleteLater()
    if not done:
        raise AssertionError(f"Timed out waiting for reply to {payload}")
    return result, elapsed_ms


def _run_daemon_tests() -> None:
    overlayd_mod = _load_module("nuka_overlayd", SCRIPT_DIR / "nuka-overlayd.py")
    client_mod = _load_module("nuka_overlayd_client", SCRIPT_DIR / "client.py")

    app = QGuiApplication.instance() or QGuiApplication([sys.argv[0]])
    assert isinstance(app, QGuiApplication)
    app.setQuitOnLastWindowClosed(False)

    tmp_dir: Path | None = None
    if os.name == "posix":
        tmp_dir = Path(tempfile.mkdtemp(prefix="nuka-overlayd-test-"))
        sock_target = str(tmp_dir / "overlayd.sock")
    else:
        sock_target = f"nuka-overlayd-test-{os.getpid()}"

    daemon = overlayd_mod.OverlayDaemon(socket_path=sock_target, watch_config=False)
    try:
        t_warm0 = time.perf_counter()
        daemon.prewarm_all()
        daemon.start_server()
        warm_ms = (time.perf_counter() - t_warm0) * 1000.0
        _pump(40)

        assert daemon.prewarmed_names == ["quicklook", "shotbar", "approval", "aidrawer"], daemon.prewarmed_names
        for name in daemon.prewarmed_names:
            win = daemon.get_window(name)
            assert not win.isVisible(), f"Pre-warmed overlay '{name}' should start hidden"
        assert not daemon.qml_warnings, f"QML warnings during pre-warm: {daemon.qml_warnings}"
        print(f"[PASS] Pre-warmed all 4 overlays hidden in {warm_ms:.1f} ms (0 QML warnings)")

        # 1. ping
        resp, dt = _ipc_roundtrip(sock_target, {"overlay": "ping"})
        assert resp == {"ok": True, "prewarmed": ["quicklook", "shotbar", "approval", "aidrawer"]}, resp
        print(f"[PASS] ping -> {resp} ({dt:.2f} ms)")

        # Optional live AF_UNIX check via stdlib-only client.py on Linux
        if hasattr(socket, "AF_UNIX"):
            unix_resp = client_mod.send_request({"overlay": "ping"}, socket_path=sock_target, timeout=1.0)
            assert unix_resp == resp, unix_resp
            print(f"[PASS] stdlib AF_UNIX client ping -> {unix_resp}")
        else:
            assert client_mod.send_request({"overlay": "ping"}, socket_path=sock_target) is None
            print("[PASS] stdlib client.py gracefully returns None when AF_UNIX is unavailable")

        # 2. quicklook show + hide-on-dismiss
        sample_md = REPO_ROOT / "docs" / "ARCHITECTURE-V2.md"
        resp, dt = _ipc_roundtrip(
            sock_target,
            {"overlay": "quicklook", "file": str(sample_md), "theme": "dark", "lang": "en"},
        )
        assert resp == {"ok": True}, resp
        _pump(40)
        ql_win = daemon.get_window("quicklook")
        ql_bridge = daemon.get_bridge("quicklook")
        assert ql_win.isVisible(), "quicklook window should be visible"
        assert ql_bridge.fileName == "ARCHITECTURE-V2.md", ql_bridge.fileName
        assert ql_bridge.previewMode == "markdown", ql_bridge.previewMode
        ql_bridge.closeWindow()
        _pump(30)
        assert not ql_win.isVisible(), "quicklook should hide on closeWindow()"
        print(f"[PASS] quicklook markdown show + hide-on-dismiss ({dt:.2f} ms)")

        # 2b. quicklook warm second show (code file)
        resp2, dt2 = _ipc_roundtrip(
            sock_target,
            {"overlay": "quicklook", "file": str(SCRIPT_DIR / "client.py"), "theme": "light", "lang": "zh"},
        )
        assert resp2 == {"ok": True}, resp2
        _pump(30)
        assert ql_win.isVisible() and ql_bridge.fileName == "client.py" and ql_bridge.previewMode == "code"
        assert ql_bridge.isDark is False and ql_bridge.isZh is True
        ql_bridge.closeWindow()
        _pump(20)
        assert not ql_win.isVisible()
        print(f"[PASS] quicklook warm code show + hide-on-dismiss ({dt2:.2f} ms)")

        # 3. shotbar show + hide-on-dismiss
        sample_img = REPO_ROOT / "assets" / "wallpapers" / "nuka-obsidian.jpg"
        resp, dt = _ipc_roundtrip(
            sock_target,
            {"overlay": "shotbar", "image": str(sample_img), "theme": "light", "lang": "zh"},
        )
        assert resp == {"ok": True}, resp
        _pump(40)
        shot_win = daemon.get_window("shotbar")
        shot_bridge = daemon.get_bridge("shotbar")
        assert shot_win.isVisible(), "shotbar window should be visible"
        assert shot_bridge.isDark is False and shot_bridge.isZh is True
        shot_bridge.closeWindow()
        _pump(30)
        assert not shot_win.isVisible(), "shotbar should hide on closeWindow()"
        print(f"[PASS] shotbar show + hide-on-dismiss ({dt:.2f} ms)")

        # 4. aidrawer show + QML Qt.quit() interception -> hide without killing daemon
        sample_agents = REPO_ROOT / "AGENTS.md"
        resp, dt = _ipc_roundtrip(
            sock_target,
            {"overlay": "aidrawer", "prompt": "", "file": str(sample_agents), "theme": "dark", "lang": "en"},
        )
        assert resp == {"ok": True}, resp
        _pump(40)
        ai_win = daemon.get_window("aidrawer")
        ai_bridge = daemon.get_bridge("aidrawer")
        assert ai_win.isVisible(), "aidrawer window should be visible"
        assert len(ai_bridge.messages) >= 1, "aidrawer should have attached file message"
        # Simulate QML Escape / Close calling Qt.quit() -> QQmlEngine.quit signal
        daemon.engine.quit.emit()
        _pump(30)
        assert not ai_win.isVisible(), "aidrawer should hide when Qt.quit() fires"
        ping_after_quit, _ = _ipc_roundtrip(sock_target, {"overlay": "ping"})
        assert ping_after_quit.get("ok") is True, "daemon must stay alive after QML Qt.quit()"
        print(f"[PASS] aidrawer show + Qt.quit() hide-on-dismiss ({dt:.2f} ms)")

        # 5. approval synchronous hold — Allow with password
        appr_win = daemon.get_window("approval")
        appr_bridge = daemon.get_bridge("approval")

        def run_approval_case(req_payload: dict[str, Any], action_fn) -> dict[str, Any]:
            sock = QLocalSocket()
            buf = bytearray()
            reply: dict[str, Any] = {}
            got_reply = False
            loop = QEventLoop()

            def on_ready() -> None:
                nonlocal got_reply
                buf.extend(bytes(sock.readAll()))
                if b"\n" in buf:
                    reply.update(json.loads(bytes(buf.split(b"\n", 1)[0]).decode("utf-8")))
                    got_reply = True
                    loop.quit()

            sock.readyRead.connect(on_ready)
            sock.connectToServer(sock_target)
            assert sock.waitForConnected(2000), sock.errorString()
            sock.write((json.dumps(req_payload, ensure_ascii=False) + "\n").encode("utf-8"))
            sock.flush()

            # Pump briefly and confirm the socket is HELD open (no premature reply)
            _pump(60)
            assert not got_reply, "approval socket must stay open until user decides!"
            assert appr_win.isVisible(), "approval window must be visible while waiting"

            # Execute user action (Allow / Deny / window close)
            action_fn()

            timer = QTimer()
            timer.setSingleShot(True)
            timer.timeout.connect(loop.quit)
            timer.start(2500)
            if not got_reply:
                loop.exec()
            timer.stop()
            sock.close()
            sock.deleteLater()
            assert got_reply, "approval client did not receive synchronous decision reply"
            _pump(30)
            assert not appr_win.isVisible(), "approval window must hide back to standby after decision"
            return reply

        req_tier2 = {
            "overlay": "approval",
            "request": {
                "tier": "tier2",
                "source": "nuka-guardd",
                "action": "pacman -S ripgrep",
                "guard": "Snapper pre-snapshot #99",
                "diff": "- none\n+ ripgrep",
                "require_auth": True,
                "has_fingerprint": False,
            },
            "theme": "dark",
            "lang": "en",
        }

        def act_allow_pwd() -> None:
            assert appr_bridge.sourceText == "nuka-guardd", appr_bridge.sourceText
            assert appr_bridge.actionText == "pacman -S ripgrep", appr_bridge.actionText
            assert appr_bridge.requireAuth is True
            assert len(appr_bridge.diffLines) == 2
            appr_bridge.setPassword("nuka-test-secret")
            appr_bridge.approve()

        rep_allow = run_approval_case(req_tier2, act_allow_pwd)
        assert rep_allow["approved"] is True, rep_allow
        assert rep_allow["method"] == "password", rep_allow
        assert rep_allow["password"] == "nuka-test-secret", rep_allow
        assert appr_bridge._password == "", "password must be scrubbed from resident bridge"
        print("[PASS] approval Tier 2 synchronous hold + password Allow")

        # 6. approval synchronous hold — Tier 1 Deny (dynamic re-bind on same window!)
        req_tier1 = {
            "overlay": "approval",
            "request": {
                "tier": "tier1",
                "source": "OpenCode (ACP)",
                "action": "Delete ~/.cache/nuka/stale.tmp",
                "guard": "Human-in-the-Loop Audit",
                "diff": "- stale.tmp",
                "require_auth": False,
            },
            "theme": "light",
            "lang": "zh",
        }

        def act_deny() -> None:
            assert appr_bridge.sourceText == "OpenCode (ACP)", appr_bridge.sourceText
            assert appr_bridge.requireAuth is False
            assert appr_bridge.isDark is False and appr_bridge.isZh is True
            appr_bridge.deny()

        rep_deny = run_approval_case(req_tier1, act_deny)
        assert rep_deny["approved"] is False, rep_deny
        assert rep_deny["method"] == "denied", rep_deny
        assert rep_deny["password"] == "", rep_deny
        print("[PASS] approval Tier 1 dynamic re-bind + synchronous Deny")

        # 7. approval Tier 1 confirm (click without password)
        rep_confirm = run_approval_case(req_tier1, lambda: appr_bridge.approve())
        assert rep_confirm["approved"] is True and rep_confirm["method"] == "confirm", rep_confirm
        print("[PASS] approval Tier 1 synchronous confirm")

        # 8. approval window close event -> intercepted as hide + denied reply
        rep_close = run_approval_case(req_tier1, lambda: appr_win.close())
        assert rep_close["approved"] is False and rep_close["method"] == "denied", rep_close
        assert rep_close.get("reason") == "window_closed", rep_close
        print("[PASS] approval window close intercepted cleanly without killing daemon")

        # 9. unknown overlay error handling + final ping
        bad_resp, _ = _ipc_roundtrip(sock_target, {"overlay": "unknown_xyz"})
        assert bad_resp.get("ok") is False, bad_resp
        final_ping, _ = _ipc_roundtrip(sock_target, {"overlay": "ping"})
        assert final_ping.get("ok") is True, final_ping
        print("[PASS] error handling + daemon liveness confirmed")

        # 10. Zero QML warnings across entire run
        assert not daemon.qml_warnings, f"Unexpected QML warnings: {daemon.qml_warnings}"
        print("[PASS] Zero QML warnings across all 4 pre-warmed overlays and state transitions.")
    finally:
        daemon.shutdown()
        QCoreApplication.processEvents()
        if tmp_dir is not None and tmp_dir.exists():
            for child in tmp_dir.iterdir():
                child.unlink(missing_ok=True)
            tmp_dir.rmdir()


def _verify_zero_pyside_client() -> None:
    code = (
        "import importlib.util, sys; "
        f"spec = importlib.util.spec_from_file_location('c', {str(SCRIPT_DIR / 'client.py')!r}); "
        "m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m); "
        "assert 'PySide6' not in sys.modules, 'PySide6 must not be imported by client.py'; "
        "assert m.default_socket_path(); "
        "print('OK')"
    )
    proc = subprocess.run([sys.executable, "-c", code], capture_output=True, text=True, check=False)
    if proc.returncode != 0 or "OK" not in proc.stdout:
        raise AssertionError(f"Zero-PySide6 client check failed: {proc.stdout}\n{proc.stderr}")
    print("[PASS] client.py verified zero-PySide6 stdlib-only import")


def _verify_render_previews() -> None:
    scripts = [
        REPO_ROOT / "apps" / "nuka-quicklook" / "render_preview.py",
        REPO_ROOT / "apps" / "nuka-shot-bar" / "render_preview.py",
        REPO_ROOT / "apps" / "nuka-approval-ui" / "render_preview.py",
        REPO_ROOT / "apps" / "nuka-ai-drawer" / "render_preview.py",
    ]
    env = os.environ.copy()
    env["QT_QPA_PLATFORM"] = "offscreen"
    env["QT_QUICK_BACKEND"] = "software"
    env["QT_QUICK_CONTROLS_STYLE"] = "Basic"
    for script in scripts:
        proc = subprocess.run(
            [sys.executable, str(script)],
            cwd=str(REPO_ROOT),
            env=env,
            capture_output=True,
            text=True,
            timeout=60,
            check=False,
        )
        combined = f"{proc.stdout}\n{proc.stderr}".strip()
        if proc.returncode != 0 or "Zero QML warnings." not in proc.stdout:
            raise AssertionError(f"{script.relative_to(REPO_ROOT)} failed (rc={proc.returncode}):\n{combined}")
        print(f"[PASS] {script.relative_to(REPO_ROOT)} -> Zero QML warnings.")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Automated self-test for nuka-overlayd")
    parser.add_argument("--skip-previews", action="store_true", help="Skip running the 4 render_preview.py scripts")
    args = parser.parse_args(argv)

    _verify_zero_pyside_client()
    _run_daemon_tests()
    if not args.skip_previews:
        _verify_render_previews()
    print("ALL OVERLAYD SELF-TESTS PASSED.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
