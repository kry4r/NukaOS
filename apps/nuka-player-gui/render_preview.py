#!/usr/bin/env python3
"""Offscreen 1280x720 renderer & functional test suite for NukaOS Native Media Player.

Verifies:
1. Real Rust `nuka-player` engine round-trip (probing a freshly generated real WAV audio
   file, discovering naturally ordered sibling queue, matching external `.srt` subtitle,
   parsing `.m3u8` playlist, saving & reloading resume progress in an isolated state file).
2. Offscreen Qt6 QML rendering (`QT_QPA_PLATFORM=offscreen` + `QT_QUICK_BACKEND=software`)
   with ZERO QML warnings across:
   - `render-player-dark.png` (Obsidian Dark cinema + chapters)
   - `render-player-light.png` (Alabaster Light cinema + chapters)
   - `render-player-audio-dark.png` (Obsidian Dark studio lossless audio + queue)
"""

from __future__ import annotations

import argparse
import importlib.util
import math
import os
from pathlib import Path
import struct
import sys
import tempfile
import wave

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
os.environ.setdefault("QT_QUICK_BACKEND", "software")
os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")
if os.name == "nt":
    os.environ.setdefault("QT_QPA_FONTDIR", r"C:\Windows\Fonts")

from PySide6.QtTest import QTest
from PySide6.QtCore import QPoint, Qt, QTimer, QUrl  # noqa: E402
from PySide6.QtGui import QFont, QGuiApplication  # noqa: E402
from PySide6.QtQml import QQmlApplicationEngine  # noqa: E402
from PySide6.QtQuick import QQuickWindow  # noqa: E402

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parent.parent


def _load_gui_module():
    spec = importlib.util.spec_from_file_location("nuka_player_gui", SCRIPT_DIR / "nuka-player-gui.py")
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = mod
    spec.loader.exec_module(mod)
    return mod


def _write_test_wav(path: Path, duration_secs: float = 0.5, sample_rate: int = 44100) -> None:
    n_frames = int(duration_secs * sample_rate)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(sample_rate)
        frames = bytearray()
        for i in range(n_frames):
            val = int(12000 * math.sin(2 * math.pi * 440.0 * i / sample_rate))
            frames.extend(struct.pack("<hh", val, val))
        wf.writeframes(bytes(frames))


def _run_functional_smoke(gui_mod) -> None:
    """Exercise real media probing, folder queue, subtitle matching, playlist & resume state."""
    with tempfile.TemporaryDirectory(prefix="nuka-player-verify-") as tmp:
        root = Path(tmp)
        state_file = root / "player-state.json"

        # Generate real media fixtures
        ep1 = root / "Track 01 - Prelude.wav"
        ep2 = root / "Track 02 - Resonance.wav"
        ep10 = root / "Track 10 - Finale.wav"
        _write_test_wav(ep1)
        _write_test_wav(ep2)
        _write_test_wav(ep10)
        (root / "Track 01 - Prelude.zh.srt").write_text("1\n00:00:00,000 --> 00:00:01,000\nNukaOS Test\n", encoding="utf-8")
        m3u = root / "session.m3u8"
        m3u.write_text(
            "#EXTM3U\n#EXTINF:240,Prelude\nTrack 01 - Prelude.wav\n#EXTINF:315,Finale\nTrack 10 - Finale.wav\n",
            encoding="utf-8",
        )

        bridge = gui_mod.PlayerBridge(
            watch_config=False,
            disable_embedded_qt=True,
            state_file=state_file,
        )
        bridge.openMedia(str(ep1))
        assert bridge.mediaKind == "audio", f"expected audio kind, got {bridge.mediaKind}"
        assert len(bridge.queue) >= 1, "expected non-empty sibling queue"
        if bridge._rust_bin:
            titles = [item["title"] for item in bridge.queue]
            assert titles == ["Track 01 - Prelude", "Track 02 - Resonance", "Track 10 - Finale"], (
                f"natural queue order mismatch: {titles}"
            )
            assert any("Prelude.zh.srt" in s for s in bridge._subtitle_tracks), (
                f"external subtitle not matched: {bridge._subtitle_tracks}"
            )
            bridge._position_secs = 42.5
            bridge._duration_secs = 180.0
            bridge.saveProgressNow()
            assert state_file.is_file(), "Rust PlayerStateStore did not persist state_file"
            bridge._refresh_recent()
            assert len(bridge.recentItems) == 1, f"expected 1 recent item, got {bridge.recentItems}"
            bridge.openMedia(str(m3u))
            assert len(bridge.queue) == 2, f"playlist load expected 2 items, got {len(bridge.queue)}"
            print("Functional check PASSED (Rust nuka-player engine live round-trip verified).")
        else:
            print("Functional check PASSED (Python fallback mode; compile nuka-player for Rust check).")


def main() -> int:
    parser = argparse.ArgumentParser(description="Render Nuka Player offscreen PNG previews")
    parser.add_argument("out_dir", nargs="?", default=None, help="Output directory for PNG renders")
    args, qt_args = parser.parse_known_args()

    out_dir = Path(args.out_dir) if args.out_dir else (REPO_ROOT / "docs" / "design" / "desktop" / "renders")
    out_dir.mkdir(parents=True, exist_ok=True)

    gui_mod = _load_gui_module()
    with tempfile.TemporaryDirectory(prefix="nuka-screen-", dir=".") as screen_dir:
        screen = Path(os.path.relpath(screen_dir)) / "screen.json"
        screen.write_text('{"screens":[{"name":"Nuka","width":1280,"height":720}]}', encoding="utf-8")
        app = QGuiApplication([sys.argv[0], "-platform", f"offscreen:configfile={screen}", *qt_args])

    _run_functional_smoke(gui_mod)

    bridge = gui_mod.PlayerBridge(
        theme_override="dark",
        lang_override="en",
        watch_config=False,
        disable_embedded_qt=True,
    )
    app.setFont(QFont(bridge.uiFont, 10))

    # Reuse the dark Obsidian wallpaper as an atmospheric cinema viewport frame for crisp visual verification
    frame_candidate = REPO_ROOT / "assets" / "wallpapers" / "nuka-obsidian.jpg"
    frame_url = QUrl.fromLocalFile(str(frame_candidate)).toString() if frame_candidate.is_file() else ""

    demo_chapters = [
        {"index": 1, "num": "01", "title": "Dust & Earth", "startSecs": 0.0, "timeLabel": "00:00:00"},
        {"index": 2, "num": "02", "title": "Coordinates", "startSecs": 1122.0, "timeLabel": "00:18:42"},
        {"index": 3, "num": "03", "title": "Endurance", "startSecs": 2538.0, "timeLabel": "00:42:18"},
        {"index": 4, "num": "04", "title": "Miller's Planet", "startSecs": 4095.0, "timeLabel": "01:08:15"},
        {"index": 5, "num": "05", "title": "Gargantua", "startSecs": 6390.0, "timeLabel": "01:46:30"},
        {"index": 6, "num": "06", "title": "Tesseract", "startSecs": 8345.0, "timeLabel": "02:19:05"},
    ]
    demo_video_queue = [
        {"index": 0, "num": "01", "title": "Interstellar.2014.4K.mkv", "target": "Interstellar.2014.4K.mkv", "kind": "video", "durationLabel": "02:49:04"},
        {"index": 1, "num": "02", "title": "Dune.Part.Two.2024.4K.mkv", "target": "Dune.Part.Two.2024.4K.mkv", "kind": "video", "durationLabel": "02:46:12"},
        {"index": 2, "num": "03", "title": "Arrival.2016.HDR10.mkv", "target": "Arrival.2016.HDR10.mkv", "kind": "video", "durationLabel": "01:56:18"},
    ]
    demo_audio_queue = [
        {"index": 0, "num": "01", "title": "01. Cornfield Chase.flac", "target": "01. Cornfield Chase.flac", "kind": "audio", "durationLabel": "02:06"},
        {"index": 1, "num": "02", "title": "02. Mountains.flac", "target": "02. Mountains.flac", "kind": "audio", "durationLabel": "03:39"},
        {"index": 2, "num": "03", "title": "03. No Time for Caution.flac", "target": "03. No Time for Caution.flac", "kind": "audio", "durationLabel": "04:06"},
        {"index": 3, "num": "04", "title": "04. Detach.flac", "target": "04. Detach.flac", "kind": "audio", "durationLabel": "06:42"},
        {"index": 4, "num": "05", "title": "05. S.T.A.Y.flac", "target": "05. S.T.A.Y.flac", "kind": "audio", "durationLabel": "06:23"},
    ]

    engine = QQmlApplicationEngine()
    warnings: list[str] = []
    engine.warnings.connect(lambda ws: warnings.extend(w.toString() for w in ws))
    engine.rootContext().setContextProperty("player", bridge)
    engine.load(QUrl.fromLocalFile(str(SCRIPT_DIR / "qml" / "Main.qml")))

    if not engine.rootObjects():
        print("ERROR: Main.qml produced no root objects", file=sys.stderr)
        for w in warnings:
            print("  QML warning:", w, file=sys.stderr)
        return 1

    win = engine.rootObjects()[0]
    win.setWidth(1280)
    win.setHeight(720)
    win.show()

    def setup_dark_video() -> None:
        bridge.setLang("en")
        bridge.setThemeMode("dark")
        bridge._engine_mode = "mpv"
        bridge.seed_preview_scene(
            title="Interstellar.2014.4K.mkv",
            kind="video",
            codec_badge="HEVC · 24fps · VAAPI",
            codec_info="HEVC 10-bit",
            audio_info="EN 5.1 DTS",
            subtitle_info="中英双语 ASS",
            engine_label="mpv · VAAPI",
            position_secs=2538.0,
            duration_secs=10144.0,
            subtitle_text="Time moves differently down there.",
            chapters=demo_chapters,
            queue=demo_video_queue,
            queue_index=0,
            rail_tab="chapters",
            preview_frame_url=frame_url,
        )

    def setup_light_video() -> None:
        bridge.setThemeMode("light")
        bridge._engine_mode = "mpv"
        bridge.seed_preview_scene(
            title="Interstellar.2014.4K.mkv",
            kind="video",
            codec_badge="HEVC · 24fps · VAAPI",
            codec_info="HEVC 10-bit",
            audio_info="EN 5.1 DTS",
            subtitle_info="中英双语 ASS",
            engine_label="mpv · VAAPI",
            position_secs=2538.0,
            duration_secs=10144.0,
            subtitle_text="Time moves differently down there.",
            chapters=demo_chapters,
            queue=demo_video_queue,
            queue_index=0,
            rail_tab="chapters",
            preview_frame_url=frame_url,
        )

    def setup_dark_audio() -> None:
        bridge.setThemeMode("dark")
        bridge._engine_mode = "mpv"
        bridge.seed_preview_scene(
            title="03. No Time for Caution.flac",
            kind="audio",
            codec_badge="FLAC · 96kHz · 24-bit",
            codec_info="FLAC 24-bit",
            audio_info="Stereo 96kHz",
            subtitle_info="Off",
            engine_label="mpv · PipeWire",
            position_secs=148.0,
            duration_secs=246.0,
            subtitle_text="",
            chapters=[],
            queue=demo_audio_queue,
            queue_index=2,
            rail_tab="queue",
            preview_frame_url="",
        )

    def idle(mode):
        bridge.setLang("zh")
        bridge.setThemeMode(mode)
        bridge._title = "播放器"
        bridge._media_kind = "idle"
        bridge._rail_visible = False
        bridge._rail_tab = "queue"
        bridge.mediaChanged.emit()
        bridge.uiChanged.emit()

    def fullscreen():
        QTest.keyClick(win, Qt.Key_F11)
        QTest.mouseMove(win, QPoint(400, 300))

    def leave_fullscreen():
        QTest.keyClick(win, Qt.Key_Escape)
        win.resize(1280, 720)
        setup_light_video()

    shots = [
        ("render-player-idle-light.png", lambda: idle("light")),
        ("render-player-idle-dark.png", lambda: idle("dark")),
        ("render-player-dark.png", setup_dark_video),
        ("render-player-overlay.png", fullscreen),
        ("render-player-fullscreen.png", lambda: QTest.mouseMove(win, QPoint(620, 330))),
        ("render-player-light.png", leave_fullscreen),
        ("render-player-audio-dark.png", setup_dark_audio),
    ]
    idx = {"i": 0}

    def capture_next() -> None:
        if idx["i"] >= len(shots):
            app.quit()
            return
        fname, setup_fn = shots[idx["i"]]
        setup_fn()

        def grab() -> None:
            assert isinstance(win, QQuickWindow)
            img = win.grabWindow()
            dest = out_dir / fname
            if not img.save(str(dest), "PNG"):
                warnings.append(f"Failed to save {dest}")
            if fname in ("render-player-overlay.png", "render-player-fullscreen.png"):
                if not win.property("isFullscreen") or win.property("showRail"):
                    warnings.append("Fullscreen did not hide rail")
                if win.property("controlsVisible") != (fname == "render-player-overlay.png"):
                    warnings.append(f"Unexpected control visibility in {fname}")
            if fname == "render-player-fullscreen.png":
                QTest.mouseMove(win, QPoint(640, 712))
                if not win.property("controlsVisible"):
                    warnings.append("Pointer failed to reveal controls")
            if fname == "render-player-light.png" and (win.property("isFullscreen") or not win.property("showRail")):
                warnings.append("Window layout was not restored")
            print(f"Saved {dest} ({img.width()}x{img.height()})")
            idx["i"] += 1
            QTimer.singleShot(80, capture_next)

        QTimer.singleShot(2400 if fname == "render-player-fullscreen.png" else 180, grab)

    QTimer.singleShot(250, capture_next)
    rc = app.exec()

    if warnings:
        print("QML WARNINGS DETECTED:", file=sys.stderr)
        for w in warnings:
            print(" ", w, file=sys.stderr)
        return 1
    print("Zero QML warnings.")
    return rc


if __name__ == "__main__":
    raise SystemExit(main())
