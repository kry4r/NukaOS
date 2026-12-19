#!/usr/bin/env python3
"""NukaOS Native Media Player GUI (Qt6 QML + PySide6 + Rust `nuka-player` engine).

Matches NukaOS's flat architectural Obsidian/Alabaster design language while backing all
probing, natural folder queuing, external subtitle matching, playlist parsing, resume
persistence, and hardware `mpv` JSON-RPC IPC (with VLC fallback) via the Rust
`nuka-player` crate (`crates/nuka-player`), alongside embedded `QtMultimedia` playback.
"""

from __future__ import annotations

import argparse
import importlib.util
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess
import sys
import time
from typing import Any

from PySide6.QtCore import (
    Property,
    QFileSystemWatcher,
    QObject,
    QTimer,
    QUrl,
    Signal,
    Slot,
)
from PySide6.QtGui import QFont, QFontDatabase, QGuiApplication
from PySide6.QtQml import QQmlApplicationEngine

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parent.parent
NUKA_CONFIG_DIR = Path.home() / ".config" / "nuka"

MEDIA_VIDEO_EXTS = {
    ".mp4", ".m4v", ".mkv", ".webm", ".mov", ".avi", ".wmv", ".flv", ".ts",
    ".m2ts", ".mts", ".mpg", ".mpeg", ".ogv", ".3gp",
}
MEDIA_AUDIO_EXTS = {
    ".mp3", ".flac", ".wav", ".ogg", ".opus", ".aac", ".m4a", ".wma", ".alac",
    ".aiff", ".aif", ".ape", ".wv", ".dsf",
}
PLAYLIST_EXTS = {".m3u", ".m3u8", ".pls"}
SUBTITLE_EXTS = {".srt", ".ass", ".ssa", ".vtt", ".sub"}

SPEED_STEPS = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0]

DARK_PALETTE: dict[str, str] = {
    "bgWindow": "#0B0B10",
    "bgChrome": "#111118",
    "bgPanel": "#101016",
    "bgSurface": "#191923",
    "bgSurfaceHover": "#232331",
    "bgViewport": "#07070B",
    "bgPill": "#181822",
    "bgActiveRow": "#262117",
    "border": "#22222E",
    "borderStrong": "#333344",
    "textPrimary": "#F2F2F6",
    "textSecondary": "#9E9EAE",
    "textMuted": "#6B6B7C",
    "gold": "#D4AF37",
    "goldSoft": "#24D4AF37",
    "goldTrack": "#2D2D3A",
    "ctaBg": "#1C1C26",
    "ctaBgHover": "#262634",
    "ctaFg": "#F4F4F8",
    "playBg": "#F2F2F6",
    "playBgHover": "#FFFFFF",
    "playFg": "#0E0E14",
    "ok": "#34D399",
    "warn": "#F59E0B",
    "danger": "#F87171",
}

LIGHT_PALETTE: dict[str, str] = {
    "bgWindow": "#F6F6F8",
    "bgChrome": "#FAFAFC",
    "bgPanel": "#F7F7F9",
    "bgSurface": "#FFFFFF",
    "bgSurfaceHover": "#EFEFF4",
    "bgViewport": "#0B0B0F",
    "bgPill": "#EFEFF4",
    "bgActiveRow": "#F2EDE0",
    "border": "#E6E6EC",
    "borderStrong": "#D4D4DF",
    "textPrimary": "#14141A",
    "textSecondary": "#5A5A68",
    "textMuted": "#8B8B9A",
    "gold": "#B38B1D",
    "goldSoft": "#22B38B1D",
    "goldTrack": "#DCDCE4",
    "ctaBg": "#17171E",
    "ctaBgHover": "#252530",
    "ctaFg": "#F7F7FA",
    "playBg": "#16161C",
    "playBgHover": "#282832",
    "playFg": "#FFFFFF",
    "ok": "#16A34A",
    "warn": "#D97706",
    "danger": "#DC2626",
}


def _find_nuka_player_bin() -> str | None:
    exe = "nuka-player.exe" if os.name == "nt" else "nuka-player"
    for candidate in (
        REPO_ROOT / "target" / "release" / exe,
        REPO_ROOT / "target" / "debug" / exe,
    ):
        if candidate.is_file():
            return str(candidate)
    return shutil.which("nuka-player")


def _detect_theme_mode() -> str:
    env_mode = os.environ.get("NUKA_THEME_MODE", "").strip().lower()
    if env_mode in ("dark", "light"):
        return env_mode
    theme_json = NUKA_CONFIG_DIR / "gpui-theme.json"
    if theme_json.is_file():
        try:
            data = json.loads(theme_json.read_text(encoding="utf-8"))
            mode = str(data.get("mode", "")).strip().lower()
            if mode in ("dark", "light"):
                return mode
        except Exception:
            pass
    return "dark"


def _detect_language() -> str:
    env_lang = os.environ.get("NUKA_LANG", "").strip().lower()
    if env_lang.startswith("zh"):
        return "zh"
    if env_lang.startswith("en"):
        return "en"
    locale_json = NUKA_CONFIG_DIR / "locale.json"
    if locale_json.is_file():
        try:
            data = json.loads(locale_json.read_text(encoding="utf-8"))
            lang = str(data.get("lang", data.get("language", ""))).strip().lower()
            if lang.startswith("zh"):
                return "zh"
            if lang.startswith("en"):
                return "en"
        except Exception:
            pass
    sys_lang = (os.environ.get("LANG") or os.environ.get("LC_ALL") or "").lower()
    return "zh" if sys_lang.startswith("zh") else "en"


def _fmt_time(seconds: float) -> str:
    sec = max(0, int(round(seconds)))
    h = sec // 3600
    m = (sec % 3600) // 60
    s = sec % 60
    if h > 0:
        return f"{h:02d}:{m:02d}:{s:02d}"
    return f"{m:02d}:{s:02d}"


def _classify_target(target: str) -> str:
    low = target.strip().lower()
    if low.startswith(("http://", "https://", "rtsp://", "rtmp://", "mms://", "udp://")):
        return "stream"
    ext = Path(target).suffix.lower()
    if ext in MEDIA_VIDEO_EXTS:
        return "video"
    if ext in MEDIA_AUDIO_EXTS:
        return "audio"
    if ext in PLAYLIST_EXTS:
        return "playlist"
    return "unknown"


class PlayerBridge(QObject):
    """Qt6 QML bridge coordinating the Rust `nuka-player` engine and embedded playback."""

    themeChanged = Signal()
    langChanged = Signal()
    mediaChanged = Signal()
    playbackChanged = Signal()
    queueChanged = Signal()
    uiChanged = Signal()
    toastChanged = Signal()
    embeddedCommand = Signal(str, "QVariant")

    def __init__(
        self,
        initial_target: str | None = None,
        theme_override: str | None = None,
        lang_override: str | None = None,
        watch_config: bool = True,
        disable_embedded_qt: bool = False,
        state_file: Path | None = None,
    ) -> None:
        super().__init__()
        self._theme_mode = theme_override if theme_override in ("dark", "light") else _detect_theme_mode()
        self._lang = lang_override if lang_override in ("en", "zh") else _detect_language()
        self._rust_bin = _find_nuka_player_bin()
        self._state_file = state_file
        self._disable_embedded = disable_embedded_qt
        self._qt_multimedia_available = (
            not disable_embedded_qt
            and importlib.util.find_spec("PySide6.QtMultimedia") is not None
        )

        # Fonts
        avail = set(QFontDatabase.families())
        if os.name == "nt":
            win_fonts = Path(os.environ.get("WINDIR", r"C:\Windows")) / "Fonts"
            for ttf in ("segoeui.ttf", "seguisb.ttf", "consola.ttf", "msyh.ttc"):
                fp = win_fonts / ttf
                if fp.exists():
                    QFontDatabase.addApplicationFont(str(fp))
            avail = set(QFontDatabase.families())
        self._ui_font = next(
            (f for f in ("Inter", "Microsoft YaHei UI", "Segoe UI", "Noto Sans CJK SC", "DejaVu Sans") if f in avail),
            "Sans Serif",
        )
        self._mono_font = next(
            (f for f in ("JetBrains Mono", "JetBrainsMono Nerd Font", "Consolas", "DejaVu Sans Mono") if f in avail),
            "Monospace",
        )

        # Backends discovered via Rust `nuka-player backends --json`
        self._backends: dict[str, Any] = self._query_backends()
        self._engine_mode: str = "embedded" if self._qt_multimedia_available else (
            "mpv" if self._backends.get("mpv") else ("vlc" if self._backends.get("vlc") else "embedded")
        )

        # Playback state
        self._target: str = ""
        self._media_url: str = ""
        self._title: str = ""
        self._media_kind: str = "idle"  # idle | video | audio | stream
        self._codec_badge: str = ""
        self._playing: bool = False
        self._position_secs: float = 0.0
        self._duration_secs: float = 0.0
        self._volume: float = 82.0
        self._muted: bool = False
        self._speed: float = 1.0
        self._ab_loop_state: str = "off"  # off | a | ab
        self._subtitle_text: str = ""
        self._preview_frame_url: str = ""

        # Metadata / tracks
        self._codec_info: str = "—"
        self._audio_info: str = "—"
        self._subtitle_info: str = "Off"
        self._mpv_connected: bool = False
        self._engine_label: str = self._compute_engine_label()
        self._audio_tracks: list[str] = []
        self._audio_track_idx: int = 0
        self._subtitle_tracks: list[str] = ["Off"]
        self._subtitle_track_idx: int = 0
        self._chapters: list[dict[str, Any]] = []
        self._queue: list[dict[str, Any]] = []
        self._queue_index: int = -1
        self._recent: list[dict[str, Any]] = []

        # UI state (keep sidebar collapsed by default on idle for a serene single-canvas stage)
        self._rail_visible: bool = False
        self._rail_tab: str = "queue"  # queue | chapters
        self._open_modal_visible: bool = False
        self._toast_text: str = ""

        # Timers
        self._toast_timer = QTimer(self)
        self._toast_timer.setSingleShot(True)
        self._toast_timer.setInterval(2800)
        self._toast_timer.timeout.connect(self._clear_toast)

        self._ipc_poll = QTimer(self)
        self._ipc_poll.setInterval(500)
        self._ipc_poll.timeout.connect(self._poll_mpv_status)

        self._last_progress_save = 0.0
        self._watcher: QFileSystemWatcher | None = None
        if watch_config:
            self._setup_config_watcher()

        self._refresh_recent()
        if initial_target:
            # Wait for the QML Loader and Connections before the first playback command.
            QTimer.singleShot(0, lambda: self.openMedia(initial_target))

    # ---- Rust CLI runner ----

    def _run_rust(self, args: list[str], timeout: float = 4.0) -> tuple[bool, str]:
        if not self._rust_bin:
            return False, "nuka-player binary not found"
        cmd = [self._rust_bin]
        if self._state_file is not None:
            cmd.extend(["--state-file", str(self._state_file)])
        cmd.extend(args)
        try:
            proc = subprocess.run(
                cmd,
                capture_output=True,
                text=True,
                timeout=timeout,
                check=False,
            )
            if proc.returncode == 0:
                return True, proc.stdout
            return False, (proc.stderr or proc.stdout).strip()
        except Exception as exc:
            return False, str(exc)

    def _query_backends(self) -> dict[str, Any]:
        ok, out = self._run_rust(["backends", "--json"])
        if ok:
            try:
                return json.loads(out)
            except Exception:
                pass
        return {
            "mpv": shutil.which("mpv"),
            "vlc": shutil.which("vlc"),
            "ffprobe": shutil.which("ffprobe"),
            "yt_dlp": shutil.which("yt-dlp"),
            "preferred": "mpv" if shutil.which("mpv") else ("vlc" if shutil.which("vlc") else None),
        }

    def _compute_engine_label(self) -> str:
        if self._engine_mode == "mpv":
            return "mpv · IPC" if self._mpv_connected else "mpv"
        if self._engine_mode == "vlc":
            return "vlc"
        if self._qt_multimedia_available:
            return "Qt FFmpeg"
        return "mpv" if self._backends.get("mpv") else "Qt FFmpeg"

    def _setup_config_watcher(self) -> None:
        self._watcher = QFileSystemWatcher(self)
        watch_paths = []
        if NUKA_CONFIG_DIR.is_dir():
            watch_paths.append(str(NUKA_CONFIG_DIR))
        for fname in ("gpui-theme.json", "locale.json"):
            p = NUKA_CONFIG_DIR / fname
            if p.exists():
                watch_paths.append(str(p))
        if watch_paths:
            self._watcher.addPaths(watch_paths)
        self._watcher.fileChanged.connect(self._on_config_changed)
        self._watcher.directoryChanged.connect(self._on_config_changed)

    def _on_config_changed(self, _path: str = "") -> None:
        new_mode = _detect_theme_mode()
        if new_mode != self._theme_mode:
            self._theme_mode = new_mode
            self.themeChanged.emit()
        new_lang = _detect_language()
        if new_lang != self._lang:
            self._lang = new_lang
            self.langChanged.emit()

    def _show_toast(self, text: str) -> None:
        self._toast_text = text
        self.toastChanged.emit()
        self._toast_timer.start()

    def _clear_toast(self) -> None:
        if self._toast_text:
            self._toast_text = ""
            self.toastChanged.emit()

    def _refresh_recent(self) -> None:
        ok, out = self._run_rust(["recent", "--json"])
        if ok:
            try:
                rows = json.loads(out)
                if isinstance(rows, list):
                    formatted = []
                    for row in rows[:12]:
                        pos = float(row.get("position_secs", 0.0))
                        dur = float(row.get("duration_secs", 0.0))
                        pct = int((pos / dur) * 100) if dur > 0.5 else 0
                        formatted.append({
                            "target": str(row.get("target", "")),
                            "title": str(row.get("title", "")) or Path(str(row.get("target", ""))).name,
                            "positionLabel": _fmt_time(pos),
                            "durationLabel": _fmt_time(dur) if dur > 0 else "--:--",
                            "percent": max(0, min(100, pct)),
                        })
                    self._recent = formatted
                    self.queueChanged.emit()
            except Exception:
                pass

    # ---- Theme & i18n properties ----

    @Property(str, notify=themeChanged)
    def themeMode(self) -> str:
        return self._theme_mode

    @Property(bool, notify=themeChanged)
    def isDark(self) -> bool:
        return self._theme_mode == "dark"

    @Property("QVariantMap", notify=themeChanged)
    def palette(self) -> dict[str, str]:
        return DARK_PALETTE if self._theme_mode == "dark" else LIGHT_PALETTE

    @Property(str, constant=True)
    def uiFont(self) -> str:
        return self._ui_font

    @Property(str, constant=True)
    def monoFont(self) -> str:
        return self._mono_font

    @Property(str, notify=langChanged)
    def lang(self) -> str:
        return self._lang

    @Property(bool, notify=langChanged)
    def isZh(self) -> bool:
        return self._lang == "zh"

    @Property(bool, notify=mediaChanged)
    def useEmbeddedEngine(self) -> bool:
        return self._qt_multimedia_available and self._engine_mode == "embedded"

    @Property(bool, notify=mediaChanged)
    def embeddedActive(self) -> bool:
        return self._qt_multimedia_available and self._engine_mode == "embedded" and bool(self._media_url)

    @Property(bool, constant=True)
    def hasMpvBackend(self) -> bool:
        return bool(self._backends.get("mpv"))

    @Property(bool, constant=True)
    def hasVlcBackend(self) -> bool:
        return bool(self._backends.get("vlc"))

    # ---- Media & Playback properties ----

    @Property(str, notify=mediaChanged)
    def target(self) -> str:
        return self._target

    @Property(str, notify=mediaChanged)
    def mediaUrl(self) -> str:
        return self._media_url

    @Property(str, notify=mediaChanged)
    def title(self) -> str:
        if self._title:
            return self._title
        return "播放器" if self._lang == "zh" else "No media loaded"

    @Property(str, notify=mediaChanged)
    def mediaKind(self) -> str:
        return self._media_kind

    @Property(str, notify=mediaChanged)
    def codecBadge(self) -> str:
        return self._codec_badge

    @Property(str, notify=mediaChanged)
    def codecInfo(self) -> str:
        return self._codec_info

    @Property(str, notify=mediaChanged)
    def audioInfo(self) -> str:
        return self._audio_info

    @Property(str, notify=mediaChanged)
    def subtitleInfo(self) -> str:
        return self._subtitle_info

    @Property(str, notify=mediaChanged)
    def engineLabel(self) -> str:
        return self._engine_label

    @Property(str, notify=mediaChanged)
    def engineMode(self) -> str:
        return self._engine_mode

    @Property(str, notify=mediaChanged)
    def currentAudioLabel(self) -> str:
        if 0 <= self._audio_track_idx < len(self._audio_tracks):
            return self._audio_tracks[self._audio_track_idx]
        return "Audio"

    @Property(str, notify=mediaChanged)
    def currentSubtitleLabel(self) -> str:
        if 0 <= self._subtitle_track_idx < len(self._subtitle_tracks):
            return self._subtitle_tracks[self._subtitle_track_idx]
        return "Off"

    @Property(str, notify=mediaChanged)
    def previewFrameUrl(self) -> str:
        return self._preview_frame_url

    @Property(str, notify=playbackChanged)
    def subtitleText(self) -> str:
        return self._subtitle_text

    @Property(bool, notify=playbackChanged)
    def playing(self) -> bool:
        return self._playing

    @Property(float, notify=playbackChanged)
    def positionSecs(self) -> float:
        return self._position_secs

    @Property(float, notify=playbackChanged)
    def durationSecs(self) -> float:
        return self._duration_secs

    @Property(float, notify=playbackChanged)
    def progressRatio(self) -> float:
        if self._duration_secs <= 0.05:
            return 0.0
        return max(0.0, min(1.0, self._position_secs / self._duration_secs))

    @Property(str, notify=playbackChanged)
    def positionLabel(self) -> str:
        return _fmt_time(self._position_secs)

    @Property(str, notify=playbackChanged)
    def durationLabel(self) -> str:
        return _fmt_time(self._duration_secs)

    @Property(float, notify=playbackChanged)
    def volume(self) -> float:
        return self._volume

    @Property(bool, notify=playbackChanged)
    def muted(self) -> bool:
        return self._muted

    @Property(float, notify=playbackChanged)
    def speed(self) -> float:
        return self._speed

    @Property(str, notify=playbackChanged)
    def speedLabel(self) -> str:
        return f"{self._speed:.2g}x"

    @Property(str, notify=playbackChanged)
    def abLoopState(self) -> str:
        return self._ab_loop_state

    @Property(bool, notify=playbackChanged)
    def mpvConnected(self) -> bool:
        return self._mpv_connected

    # ---- Queue / Chapters / UI properties ----

    @Property("QVariantList", notify=queueChanged)
    def chapters(self) -> list[dict[str, Any]]:
        return self._chapters

    @Property(int, notify=playbackChanged)
    def activeChapterIndex(self) -> int:
        active = -1
        for i, ch in enumerate(self._chapters):
            if float(ch.get("startSecs", 0.0)) <= self._position_secs + 0.5:
                active = i
        return active

    @Property("QVariantList", notify=queueChanged)
    def queue(self) -> list[dict[str, Any]]:
        return self._queue

    @Property(int, notify=queueChanged)
    def queueIndex(self) -> int:
        return self._queue_index

    @Property("QVariantList", notify=queueChanged)
    def recentItems(self) -> list[dict[str, Any]]:
        return self._recent

    @Property(bool, notify=uiChanged)
    def railVisible(self) -> bool:
        return self._rail_visible

    @Property(str, notify=uiChanged)
    def railTab(self) -> str:
        return self._rail_tab

    @Property(bool, notify=uiChanged)
    def openModalVisible(self) -> bool:
        return self._open_modal_visible

    @Property(str, notify=toastChanged)
    def toastText(self) -> str:
        return self._toast_text

    # ---- Slots for QML ----

    @Slot(str)
    def setThemeMode(self, mode: str) -> None:
        m = mode.strip().lower()
        if m in ("dark", "light") and m != self._theme_mode:
            self._theme_mode = m
            self.themeChanged.emit()

    @Slot(str)
    def setLang(self, lang: str) -> None:
        l = "zh" if lang.strip().lower().startswith("zh") else "en"
        if l != self._lang:
            self._lang = l
            self.langChanged.emit()

    @Slot(bool)
    def setRailVisible(self, visible: bool) -> None:
        if self._rail_visible != visible:
            self._rail_visible = visible
            self.uiChanged.emit()

    @Slot()
    def toggleRail(self) -> None:
        self._rail_visible = not self._rail_visible
        self.uiChanged.emit()

    @Slot(str)
    def selectRailTab(self, tab: str) -> None:
        if tab in ("queue", "chapters") and tab != self._rail_tab:
            self._rail_tab = tab
            self.uiChanged.emit()

    @Slot(result=bool)
    def toggleExternalFullscreen(self) -> bool:
        if self._engine_mode != "mpv" or not self._mpv_connected or self._media_kind == "audio":
            return False
        ok, error = self._run_rust(["control", "fullscreen"])
        if not ok:
            self._show_toast(error)
        return True

    @Slot(str)
    def setRailTab(self, tab: str) -> None:
        if tab in ("queue", "chapters"):
            changed = (self._rail_tab != tab) or (not self._rail_visible)
            self._rail_tab = tab
            self._rail_visible = True
            if changed:
                self.uiChanged.emit()

    @Slot(bool)
    def setOpenModalVisible(self, visible: bool) -> None:
        if self._open_modal_visible != visible:
            self._open_modal_visible = visible
            if visible:
                self._refresh_recent()
            self.uiChanged.emit()

    @Slot(str)
    def openMedia(self, raw_target: str, preserve_queue: bool = False) -> None:
        target = raw_target.strip()
        if not target:
            return
        if target.startswith("file://"):
            target = QUrl(target).toLocalFile()

        # Handle dropped subtitle file onto active video
        if Path(target).suffix.lower() in SUBTITLE_EXTS and self._target:
            label = Path(target).name
            if label not in self._subtitle_tracks:
                self._subtitle_tracks.append(label)
            self._subtitle_track_idx = self._subtitle_tracks.index(label)
            self._subtitle_info = label
            self.mediaChanged.emit()
            self._show_toast(f"Loaded subtitle: {label}" if not self.isZh else f"已加载字幕：{label}")
            return

        # Handle playlist file (.m3u/.m3u8/.pls)
        if Path(target).suffix.lower() in PLAYLIST_EXTS and Path(target).is_file():
            self._load_playlist_file(Path(target))
            return

        self._open_modal_visible = False
        self.uiChanged.emit()

        self._target = target
        self._title = Path(target).name if not target.startswith(("http://", "https://", "rtsp://")) else target
        self._media_kind = _classify_target(target)
        if self._media_kind == "unknown":
            self._media_kind = "video"
        self._media_url = (
            target
            if target.startswith(("http://", "https://", "rtsp://", "rtmp://"))
            else QUrl.fromLocalFile(str(Path(target).resolve())).toString()
        )
        self._position_secs = 0.0
        self._duration_secs = 0.0
        self._subtitle_text = ""

        # Probe real metadata via Rust `nuka-player probe --json`
        self._probe_active_target(target)
        # Discover sibling folder queue via Rust `nuka-player queue --json` unless playing a loaded playlist
        if not preserve_queue and not target.startswith(("http://", "https://", "rtsp://", "rtmp://")):
            self._discover_queue(target)

        # Resume position if saved in Rust PlayerStateStore
        for rec in self._recent:
            if rec.get("target") == target and 5 < rec.get("percent", 0) < 95:
                break

        self._playing = True
        self._engine_label = self._compute_engine_label()
        self.mediaChanged.emit()
        self.playbackChanged.emit()

        if self._engine_mode == "mpv" and self._backends.get("mpv"):
            self._launch_mpv_engine()
        elif self._qt_multimedia_available:
            self.embeddedCommand.emit("load", self._media_url)

    def _probe_active_target(self, target: str) -> None:
        ok, out = self._run_rust(["probe", target, "--json"])
        if not ok:
            ext = Path(target).suffix.lstrip(".").upper() or "MEDIA"
            self._codec_badge = ext
            self._codec_info = ext
            self._audio_info = "Stereo"
            self._audio_tracks = ["Default"]
            self._audio_track_idx = 0
            self._subtitle_tracks = ["Off"]
            self._subtitle_track_idx = 0
            self._subtitle_info = "Off"
            self._chapters = []
            self.queueChanged.emit()
            return
        try:
            data = json.loads(out)
        except Exception:
            return
        self._title = str(data.get("title") or self._title)
        self._media_kind = str(data.get("kind") or self._media_kind)
        if data.get("duration_secs"):
            self._duration_secs = float(data["duration_secs"])

        vcodec = str(data.get("video_codec") or "").strip()
        acodec = str(data.get("audio_codec") or "").strip()
        w = int(data.get("width") or 0)
        h = int(data.get("height") or 0)
        fps = float(data.get("fps") or 0.0)
        badge_parts = []
        if vcodec:
            badge_parts.append(vcodec.upper())
        elif acodec:
            badge_parts.append(acodec.upper())
        if w > 0 and h > 0:
            badge_parts.append(f"{w}×{h}")
        if fps > 0.1:
            badge_parts.append(f"{fps:.0f}fps")
        hw = "VAAPI" if platform.system() == "Linux" else "HW"
        if vcodec:
            badge_parts.append(hw)
        self._codec_badge = " · ".join(badge_parts) if badge_parts else Path(target).suffix.lstrip(".").upper()

        if vcodec:
            self._codec_info = f"{vcodec.upper()}" + (f" · {w}×{h}" if w > 0 and h > 0 else "")
        elif acodec:
            self._codec_info = acodec.upper()
        else:
            self._codec_info = Path(target).suffix.lstrip(".").upper() or "MEDIA"

        audio_tracks = data.get("audio_tracks") or []
        if audio_tracks:
            self._audio_tracks = [
                f"{str(t.get('language') or 'UND').upper()} {t.get('channels') or 2}ch"
                for t in audio_tracks
            ]
            t0 = audio_tracks[0]
            self._audio_info = f"{str(t0.get('language') or 'UND').upper()} {str(t0.get('codec') or acodec or '').upper()}".strip()
        else:
            self._audio_tracks = [str(acodec or "Default").upper()]
            self._audio_info = str(acodec or "Stereo").upper()
        self._audio_track_idx = 0

        subs = ["Off"]
        for st in data.get("subtitle_tracks") or []:
            lbl = st.get("title") or st.get("language") or f"Track {st.get('id', st.get('index', 0))}"
            subs.append(str(lbl))
        for ext_sub in data.get("external_subtitles") or []:
            subs.append(Path(str(ext_sub)).name)
        self._subtitle_tracks = subs
        self._subtitle_track_idx = 1 if len(subs) > 1 else 0
        self._subtitle_info = subs[self._subtitle_track_idx]

        ch_list = []
        for idx, ch in enumerate(data.get("chapters") or []):
            s = float(ch.get("start_secs", 0.0))
            ch_list.append({
                "index": idx + 1,
                "num": f"{idx + 1:02d}",
                "title": str(ch.get("title") or f"Chapter {idx + 1}"),
                "startSecs": s,
                "timeLabel": _fmt_time(s),
            })
        self._chapters = ch_list
        if ch_list:
            self._rail_tab = "chapters"
        self.queueChanged.emit()

    def _discover_queue(self, target: str) -> None:
        ok, out = self._run_rust(["queue", target, "--json"])
        if not ok:
            self._queue = [{
                "index": 0,
                "num": "01",
                "title": Path(target).name,
                "target": target,
                "kind": self._media_kind,
                "durationLabel": _fmt_time(self._duration_secs) if self._duration_secs > 0 else "",
            }]
            self._queue_index = 0
            self.queueChanged.emit()
            return
        try:
            items = json.loads(out)
        except Exception:
            return
        resolved = str(Path(target).resolve())
        q = []
        cur_idx = 0
        for idx, item in enumerate(items):
            t = str(item.get("target", ""))
            if str(Path(t).resolve()) == resolved:
                cur_idx = idx
            q.append({
                "index": idx,
                "num": f"{idx + 1:02d}",
                "title": str(item.get("title") or Path(t).name),
                "target": t,
                "kind": str(item.get("kind") or "video"),
                "durationLabel": _fmt_time(float(item["duration_secs"])) if item.get("duration_secs") else "",
            })
        self._queue = q
        self._queue_index = cur_idx
        self.queueChanged.emit()

    def _load_playlist_file(self, path: Path) -> None:
        ok, out = self._run_rust(["playlist", str(path), "--json"])
        if not ok:
            self._show_toast(f"Failed to read playlist: {path.name}")
            return
        try:
            items = json.loads(out)
        except Exception:
            return
        if not items:
            self._show_toast("Playlist is empty" if not self.isZh else "播放列表为空")
            return
        q = []
        for idx, item in enumerate(items):
            t = str(item.get("target", ""))
            q.append({
                "index": idx,
                "num": f"{idx + 1:02d}",
                "title": str(item.get("title") or Path(t).name),
                "target": t,
                "kind": str(item.get("kind") or _classify_target(t)),
                "durationLabel": _fmt_time(float(item["duration_secs"])) if item.get("duration_secs") else "",
            })
        self._queue = q
        self._queue_index = 0
        self._rail_tab = "queue"
        self.queueChanged.emit()
        self.openMedia(q[0]["target"], preserve_queue=True)

    def _launch_mpv_engine(self) -> None:
        if not self._target:
            return
        args = ["play", self._target]
        if self._position_secs > 1.0:
            args.extend(["--start", f"{self._position_secs:.1f}"])
        if self._media_kind == "audio":
            args.append("--audio-only")
        ok, msg = self._run_rust(args, timeout=5.0)
        if ok:
            self._mpv_connected = True
            self._engine_label = "mpv · IPC"
            self._ipc_poll.start()
            self.mediaChanged.emit()
            self._show_toast("Hardware mpv IPC connected" if not self.isZh else "已连接 mpv 硬件解码引擎")
        else:
            self._show_toast(msg or "mpv unavailable")

    def _poll_mpv_status(self) -> None:
        if self._engine_mode != "mpv":
            self._ipc_poll.stop()
            return
        ok, out = self._run_rust(["status", "--json"], timeout=1.5)
        if not ok:
            if self._mpv_connected:
                self._mpv_connected = False
                self._engine_label = self._compute_engine_label()
                self.mediaChanged.emit()
            return
        try:
            st = json.loads(out)
        except Exception:
            return
        was_connected = self._mpv_connected
        self._mpv_connected = bool(st.get("running", st.get("connected", False)))
        if was_connected != self._mpv_connected:
            self._engine_label = self._compute_engine_label()
            self.mediaChanged.emit()
        if self._mpv_connected:
            self._playing = not bool(st.get("paused", False))
            self._position_secs = float(st.get("position_secs", self._position_secs))
            self._duration_secs = float(st.get("duration_secs", self._duration_secs))
            self._volume = float(st.get("volume", self._volume))
            self._muted = bool(st.get("muted", self._muted))
            self._speed = float(st.get("speed", self._speed))
            self.playbackChanged.emit()

    # ---- Playback control slots ----

    @Slot()
    def togglePlayPause(self) -> None:
        if not self._target:
            self.setOpenModalVisible(True)
            return
        self._playing = not self._playing
        self.playbackChanged.emit()
        if self._engine_mode == "mpv" and self._mpv_connected:
            self._run_rust(["control", "toggle"])
        else:
            self.embeddedCommand.emit("play" if self._playing else "pause", None)
        self.saveProgressNow()

    @Slot(float)
    def seekTo(self, secs: float) -> None:
        clamped = max(0.0, min(self._duration_secs if self._duration_secs > 0 else secs, secs))
        self._position_secs = clamped
        self.playbackChanged.emit()
        if self._engine_mode == "mpv" and self._mpv_connected:
            self._run_rust(["control", "seek-to", f"{clamped:.2f}"])
        else:
            self.embeddedCommand.emit("seek", int(clamped * 1000))

    @Slot(float)
    def seekRatio(self, ratio: float) -> None:
        if self._duration_secs > 0:
            self.seekTo(max(0.0, min(1.0, ratio)) * self._duration_secs)

    @Slot(float)
    def seekRelative(self, delta: float) -> None:
        self.seekTo(self._position_secs + delta)

    @Slot(float)
    def setVolume(self, vol: float) -> None:
        v = max(0.0, min(150.0, vol))
        self._volume = v
        if v > 0 and self._muted:
            self._muted = False
        self.playbackChanged.emit()
        if self._engine_mode == "mpv" and self._mpv_connected:
            self._run_rust(["control", "volume", f"{v:.0f}"])
        else:
            self.embeddedCommand.emit("volume", min(1.0, v / 100.0))

    @Slot()
    def toggleMute(self) -> None:
        self._muted = not self._muted
        self.playbackChanged.emit()
        if self._engine_mode == "mpv" and self._mpv_connected:
            self._run_rust(["control", "mute"])
        else:
            self.embeddedCommand.emit("mute", self._muted)

    @Slot()
    def cycleSpeed(self) -> None:
        try:
            idx = SPEED_STEPS.index(self._speed)
            nxt = SPEED_STEPS[(idx + 1) % len(SPEED_STEPS)]
        except ValueError:
            nxt = 1.0
        self.setSpeed(nxt)

    @Slot(float)
    def setSpeed(self, speed: float) -> None:
        s = max(0.25, min(4.0, round(speed, 2)))
        self._speed = s
        self.playbackChanged.emit()
        if self._engine_mode == "mpv" and self._mpv_connected:
            self._run_rust(["control", "speed", f"{s:.2f}"])
        else:
            self.embeddedCommand.emit("speed", s)
        self._show_toast(f"Speed {self.speedLabel}" if not self.isZh else f"倍速 {self.speedLabel}")

    @Slot()
    def cycleAudioTrack(self) -> None:
        if len(self._audio_tracks) > 1:
            self._audio_track_idx = (self._audio_track_idx + 1) % len(self._audio_tracks)
            self._audio_info = self._audio_tracks[self._audio_track_idx]
            self.mediaChanged.emit()
        if self._engine_mode == "mpv" and self._mpv_connected:
            self._run_rust(["control", "audio"])
        self._show_toast(f"Audio: {self.currentAudioLabel}" if not self.isZh else f"音轨：{self.currentAudioLabel}")

    @Slot()
    def cycleSubtitleTrack(self) -> None:
        if len(self._subtitle_tracks) > 1:
            self._subtitle_track_idx = (self._subtitle_track_idx + 1) % len(self._subtitle_tracks)
            self._subtitle_info = self._subtitle_tracks[self._subtitle_track_idx]
            self.mediaChanged.emit()
        if self._engine_mode == "mpv" and self._mpv_connected:
            self._run_rust(["control", "sub"])
        self._show_toast(f"Subtitles: {self.currentSubtitleLabel}" if not self.isZh else f"字幕：{self.currentSubtitleLabel}")

    @Slot()
    def toggleAbLoop(self) -> None:
        nxt = {"off": "a", "a": "ab", "ab": "off"}[self._ab_loop_state]
        self._ab_loop_state = nxt
        self.playbackChanged.emit()
        if self._engine_mode == "mpv" and self._mpv_connected:
            self._run_rust(["control", "ab-loop"])
        labels = {"off": "A-B Loop Off", "a": "Loop Point A Set", "ab": "A-B Loop Active"}
        self._show_toast(labels[nxt])

    @Slot()
    def takeScreenshot(self) -> None:
        if self._engine_mode == "mpv" and self._mpv_connected:
            self._run_rust(["control", "screenshot"])
            self._show_toast("Screenshot saved via mpv" if not self.isZh else "已通过 mpv 保存截图")
        else:
            self._show_toast("Use mpv for screenshots" if not self.isZh else "请切换至 mpv 截图")

    @Slot()
    def toggleEngineMode(self) -> None:
        if self._engine_mode == "embedded":
            if self._backends.get("mpv"):
                self._engine_mode = "mpv"
                self.embeddedCommand.emit("pause", None)
                self.mediaChanged.emit()
                self._launch_mpv_engine()
            else:
                self._show_toast("Install mpv for hardware cinema IPC" if not self.isZh else "安装 mpv 后可启用硬件解码 IPC")
                return
        else:
            if not self._qt_multimedia_available:
                self._show_toast("Qt Multimedia unavailable" if not self.isZh else "Qt 多媒体组件不可用")
                return
            if self._mpv_connected:
                self._run_rust(["control", "pause"])
            self._engine_mode = "embedded"
            self._mpv_connected = False
            self._ipc_poll.stop()
            self.mediaChanged.emit()
            if self._media_url:
                self.embeddedCommand.emit("load", self._media_url)
                if self._position_secs > 1.0:
                    pos_ms = int(self._position_secs * 1000)
                    QTimer.singleShot(150, lambda ms=pos_ms: self.embeddedCommand.emit("seek", ms))
        self._engine_label = self._compute_engine_label()
        self.mediaChanged.emit()
        self.playbackChanged.emit()

    @Slot(int)
    def playQueueIndex(self, idx: int) -> None:
        if 0 <= idx < len(self._queue):
            self._queue_index = idx
            self.queueChanged.emit()
            self.openMedia(str(self._queue[idx]["target"]), preserve_queue=True)

    @Slot()
    def nextTrack(self) -> None:
        if self._queue and self._queue_index + 1 < len(self._queue):
            self.playQueueIndex(self._queue_index + 1)

    @Slot()
    def prevTrack(self) -> None:
        if self._position_secs > 4.0:
            self.seekTo(0.0)
        elif self._queue and self._queue_index > 0:
            self.playQueueIndex(self._queue_index - 1)

    @Slot(int)
    def jumpToChapter(self, idx: int) -> None:
        if 0 <= idx < len(self._chapters):
            self.seekTo(float(self._chapters[idx]["startSecs"]))

    # ---- Embedded QtMultimedia feedback slots ----

    @Slot(float, float)
    def onEmbeddedProgress(self, pos_ms: float, dur_ms: float) -> None:
        self._position_secs = max(0.0, pos_ms / 1000.0)
        if dur_ms > 0:
            self._duration_secs = dur_ms / 1000.0
        self.playbackChanged.emit()
        now = time.monotonic()
        if now - self._last_progress_save >= 5.0 and self._target and self._duration_secs > 5.0:
            self._last_progress_save = now
            self.saveProgressNow()

    @Slot(bool)
    def onEmbeddedPlayingChanged(self, is_playing: bool) -> None:
        if self._playing != is_playing:
            self._playing = is_playing
            self.playbackChanged.emit()

    @Slot()
    def saveProgressNow(self) -> None:
        if not self._target or self._duration_secs <= 0.1:
            return
        self._run_rust([
            "save-progress",
            self._target,
            "--title",
            self._title,
            f"{self._position_secs:.2f}",
            f"{self._duration_secs:.2f}",
        ])

    # ---- Preview / demo seeder (only called by render_preview.py) ----

    def seed_preview_scene(
        self,
        *,
        title: str,
        kind: str,
        codec_badge: str,
        codec_info: str,
        audio_info: str,
        subtitle_info: str,
        engine_label: str,
        position_secs: float,
        duration_secs: float,
        subtitle_text: str,
        chapters: list[dict[str, Any]],
        queue: list[dict[str, Any]],
        queue_index: int = 0,
        rail_tab: str = "chapters",
        preview_frame_url: str = "",
    ) -> None:
        self._target = title
        self._title = title
        self._media_kind = kind
        self._codec_badge = codec_badge
        self._codec_info = codec_info
        self._audio_info = audio_info
        self._subtitle_info = subtitle_info
        self._engine_label = engine_label
        self._audio_tracks = [audio_info]
        self._audio_track_idx = 0
        self._subtitle_tracks = ["Off", subtitle_info]
        self._subtitle_track_idx = 1 if subtitle_info != "Off" else 0
        self._position_secs = position_secs
        self._duration_secs = duration_secs
        self._playing = True
        self._subtitle_text = subtitle_text
        self._chapters = chapters
        self._queue = queue
        self._queue_index = queue_index
        self._rail_tab = rail_tab
        self._rail_visible = True
        self._preview_frame_url = preview_frame_url
        self.mediaChanged.emit()
        self.playbackChanged.emit()
        self.queueChanged.emit()
        self.uiChanged.emit()


def main() -> int:
    parser = argparse.ArgumentParser(description="NukaOS Native Media Player")
    parser.add_argument("target", nargs="?", default=None, help="Optional media file, playlist, or URL")
    parser.add_argument("--theme", choices=["dark", "light"], default=None, help="Force theme polarity")
    parser.add_argument("--lang", choices=["en", "zh"], default=None, help="Force UI language")
    args, qt_args = parser.parse_known_args()

    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")
    app = QGuiApplication([sys.argv[0], *qt_args])
    app.setApplicationName("nuka-player")
    app.setApplicationDisplayName("Player")
    app.setDesktopFileName("nuka-player")

    bridge = PlayerBridge(
        initial_target=args.target,
        theme_override=args.theme,
        lang_override=args.lang,
        watch_config=True,
    )
    app.setFont(QFont(bridge.uiFont, 10))
    app.aboutToQuit.connect(bridge.saveProgressNow)

    engine = QQmlApplicationEngine()
    engine.rootContext().setContextProperty("player", bridge)
    engine.load(QUrl.fromLocalFile(str(SCRIPT_DIR / "qml" / "Main.qml")))
    if not engine.rootObjects():
        return 1
    return app.exec()


if __name__ == "__main__":
    raise SystemExit(main())
