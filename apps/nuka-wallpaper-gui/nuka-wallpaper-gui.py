#!/usr/bin/env python3
"""NukaOS v3.0 Wallpaper Studio Pro (Qt6 QML + PySide6).

3-pane architectural wallpaper studio:
- Left sidebar: Search, category filters, watched folders, paired Obsidian/Alabaster slots
- Center gallery: 3-column 16:9 grid with true resolution badges, favorites & Random/Import
- Right live inspector: Miniature NukaOS desktop mockup (Top Bar + Dock), Monitor target,
  Fit mode, Transition animation, Slideshow + Shuffle, Lockscreen Sync, and Apply actions.
"""

from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import random
import shutil
import struct
import subprocess
import sys
from typing import Any

from PySide6.QtCore import Property, QObject, QTimer, QUrl, Signal, Slot
from PySide6.QtGui import QFont, QFontDatabase, QGuiApplication
from PySide6.QtQml import QQmlApplicationEngine

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parent.parent
NUKA_CONFIG_DIR = Path.home() / ".config" / "nuka"

OFFICIAL_TITLES: dict[str, tuple[str, str]] = {
    "nuka-obsidian": ("Obsidian Planes", "曜石几何"),
    "nuka-monolith-dark": ("Brutalist Monolith", "粗野主义石碑"),
    "nuka-titanium-dark": ("Titanium Waves", "钛黑波纹"),
    "nuka-alabaster": ("Alabaster Planes", "雪花石几何"),
    "nuka-arches-light": ("Alabaster Arches", "雪花石拱廊"),
    "nuka-courtyard-light": ("Minimal Courtyard", "极简庭院"),
}


def _detect_is_dark(override: str | None = None) -> bool:
    if override in ("dark", "light"):
        return override == "dark"
    gpui = NUKA_CONFIG_DIR / "gpui-theme.json"
    if gpui.is_file():
        try:
            d = json.loads(gpui.read_text(encoding="utf-8"))
            if "is_dark" in d:
                return bool(d["is_dark"])
        except (OSError, json.JSONDecodeError):
            pass
    return True


def _detect_is_zh(override: str | None = None) -> bool:
    if override:
        return override.lower().startswith("zh")
    loc = NUKA_CONFIG_DIR / "locale.json"
    if loc.is_file():
        try:
            d = json.loads(loc.read_text(encoding="utf-8"))
            lang = str(d.get("lang") or d.get("locale") or "")
            if lang:
                return lang.lower().startswith("zh")
        except (OSError, json.JSONDecodeError):
            pass
    return (os.environ.get("LC_ALL") or os.environ.get("LANG") or "").lower().startswith("zh")


def _resolve_fonts() -> tuple[str, str]:
    if os.name == "nt":
        win_fonts = Path(os.environ.get("WINDIR", r"C:\Windows")) / "Fonts"
        for ttf in ("segoeui.ttf", "seguisb.ttf", "consola.ttf", "msyh.ttc"):
            p = win_fonts / ttf
            if p.exists():
                QFontDatabase.addApplicationFont(str(p))
    avail = set(QFontDatabase.families())
    ui = next((f for f in ("Inter", "Segoe UI", "Noto Sans", "Arial") if f in avail), "Sans Serif")
    mono = next((f for f in ("JetBrains Mono", "Consolas", "Courier New") if f in avail), ui)
    return ui, mono


def _resolve_icon_dir() -> str:
    for cand in (
        REPO_ROOT / "shell" / "caelestia-nuka" / "icons",
        Path("/usr/share/nuka/shell/icons"),
    ):
        if cand.is_dir():
            return QUrl.fromLocalFile(str(cand)).toString().rstrip("/") + "/"
    return ""


def _find_cli() -> str | None:
    on_path = shutil.which("nuka-wallpaper")
    if on_path:
        return on_path
    for cand in (
        REPO_ROOT / "target" / "release" / ("nuka-wallpaper.exe" if os.name == "nt" else "nuka-wallpaper"),
        REPO_ROOT / "target" / "debug" / ("nuka-wallpaper.exe" if os.name == "nt" else "nuka-wallpaper"),
    ):
        if cand.is_file():
            return str(cand)
    return None


def _probe_image_dims(path: Path) -> tuple[int, int]:
    try:
        data = path.read_bytes()[:65536]
    except OSError:
        return (0, 0)
    # PNG
    if len(data) >= 24 and data[:8] == b"\x89PNG\r\n\x1a\n":
        w, h = struct.unpack(">II", data[16:24])
        return (w, h)
    # JPEG
    if len(data) >= 4 and data[0] == 0xFF and data[1] == 0xD8:
        i = 2
        n = len(data)
        while i + 9 < n:
            if data[i] != 0xFF:
                i += 1
                continue
            while i < n and data[i] == 0xFF:
                i += 1
            if i >= n:
                break
            marker = data[i]
            i += 1
            if marker in (0xD9, 0xDA) or i + 2 > n:
                break
            seg_len = struct.unpack(">H", data[i : i + 2])[0]
            if seg_len < 2 or i + seg_len > n:
                break
            if marker in (0xC0, 0xC1, 0xC2, 0xC3, 0xC5, 0xC6, 0xC7, 0xC9, 0xCA, 0xCB) and seg_len >= 7:
                h, w = struct.unpack(">HH", data[i + 3 : i + 7])
                return (w, h)
            i += seg_len
    return (0, 0)


def _format_size(size_bytes: int) -> str:
    if size_bytes >= 1024 * 1024:
        return f"{size_bytes / (1024 * 1024):.1f} MB"
    if size_bytes >= 1024:
        return f"{size_bytes / 1024:.0f} KB"
    return f"{size_bytes} B"


def _pretty_title(stem: str, is_zh: bool) -> str:
    if stem in OFFICIAL_TITLES:
        return OFFICIAL_TITLES[stem][1] if is_zh else OFFICIAL_TITLES[stem][0]
    cleaned = stem.replace("nuka-", "").replace("-", " ").replace("_", " ").strip()
    return cleaned.title() if cleaned else stem


class WallpaperStudioBridge(QObject):
    stateChanged = Signal()

    def __init__(
        self,
        theme_override: str | None = None,
        lang_override: str | None = None,
        preview_mode: bool = False,
        parent: QObject | None = None,
    ) -> None:
        super().__init__(parent)
        self._ui_font, self._mono_font = _resolve_fonts()
        self._icon_base = _resolve_icon_dir()
        self._is_dark = _detect_is_dark(theme_override)
        self._is_zh = _detect_is_zh(lang_override)
        self._preview_mode = preview_mode
        self._filter = "all"
        self._search = ""
        self._target_mode = "dark" if self._is_dark else "light"
        self._selected_monitor = "All"
        self._monitors: list[str] = ["All", "DP-1", "eDP-1"] if preview_mode else ["All"]
        self._fit_mode = "fill"
        self._transition = "fade"
        self._sync_lockscreen = True
        self._slideshow_mins = 30 if preview_mode else 0
        self._shuffle = False
        self._dark_wp = ""
        self._light_wp = ""
        self._selected_path = ""
        self._directories: list[dict[str, str]] = []
        self._entries: list[dict[str, Any]] = []
        self.refreshCatalog()

    @Property(bool, constant=True)
    def previewMode(self) -> bool:
        return self._preview_mode

    @Property(str, constant=True)
    def uiFont(self) -> str:
        return self._ui_font

    @Property(str, constant=True)
    def monoFont(self) -> str:
        return self._mono_font

    @Property(str, constant=True)
    def iconBase(self) -> str:
        return self._icon_base

    @Property(bool, notify=stateChanged)
    def isDark(self) -> bool:
        return self._is_dark

    @Property(bool, notify=stateChanged)
    def isZh(self) -> bool:
        return self._is_zh

    @Property(str, notify=stateChanged)
    def activeFilter(self) -> str:
        return self._filter

    @Property(str, notify=stateChanged)
    def searchQuery(self) -> str:
        return self._search

    @Property(str, notify=stateChanged)
    def targetMode(self) -> str:
        return self._target_mode

    @Property(str, notify=stateChanged)
    def selectedMonitor(self) -> str:
        return self._selected_monitor

    @Property("QVariantList", notify=stateChanged)
    def monitors(self) -> list[str]:
        return self._monitors

    @Property(str, notify=stateChanged)
    def fitMode(self) -> str:
        return self._fit_mode

    @Property(str, notify=stateChanged)
    def transitionKind(self) -> str:
        return self._transition

    @Property(bool, notify=stateChanged)
    def syncLockscreen(self) -> bool:
        return self._sync_lockscreen

    @Property(int, notify=stateChanged)
    def slideshowMins(self) -> int:
        return self._slideshow_mins

    @Property(bool, notify=stateChanged)
    def shuffleEnabled(self) -> bool:
        return self._shuffle

    @Property(str, notify=stateChanged)
    def darkWallpaperUrl(self) -> str:
        return QUrl.fromLocalFile(self._dark_wp).toString() if self._dark_wp else ""

    @Property(str, notify=stateChanged)
    def lightWallpaperUrl(self) -> str:
        return QUrl.fromLocalFile(self._light_wp).toString() if self._light_wp else ""

    @Property(str, notify=stateChanged)
    def selectedPath(self) -> str:
        return self._selected_path

    @Property("QVariantMap", notify=stateChanged)
    def selectedEntry(self) -> dict[str, Any]:
        for e in self._entries:
            if e["path"] == self._selected_path:
                return e
        return self._entries[0] if self._entries else {}

    @Property("QVariantList", notify=stateChanged)
    def folders(self) -> list[dict[str, str]]:
        return self._directories

    @Property("QVariantMap", notify=stateChanged)
    def counts(self) -> dict[str, int]:
        return {
            "all": len(self._entries),
            "official": sum(1 for e in self._entries if e["collection"] == "official"),
            "favorites": sum(1 for e in self._entries if e["favorite"]),
            "dark": sum(1 for e in self._entries if e["tone"] == "dark"),
            "light": sum(1 for e in self._entries if e["tone"] == "light"),
            "custom": sum(1 for e in self._entries if e["collection"] == "custom"),
        }

    @Property("QVariantList", notify=stateChanged)
    def entries(self) -> list[dict[str, Any]]:
        q = self._search.strip().lower()
        out = []
        for e in self._entries:
            if self._filter == "official" and e["collection"] != "official":
                continue
            if self._filter == "custom" and e["collection"] != "custom":
                continue
            if self._filter == "dark" and e["tone"] != "dark":
                continue
            if self._filter == "light" and e["tone"] != "light":
                continue
            if self._filter == "favorites" and not e["favorite"]:
                continue
            if q and q not in e["title"].lower() and q not in e["name"].lower() and q not in e["filename"].lower():
                continue
            out.append(e)
        return out

    @Slot(str)
    def setFilter(self, key: str) -> None:
        if key != self._filter:
            self._filter = key
            self.stateChanged.emit()

    @Slot(str)
    def setSearchQuery(self, text: str) -> None:
        if text != self._search:
            self._search = text
            self.stateChanged.emit()

    @Slot(str)
    def selectWallpaper(self, path: str) -> None:
        if path and path != self._selected_path:
            self._selected_path = path
            self.stateChanged.emit()

    @Slot(str)
    def setTargetMode(self, mode: str) -> None:
        if mode in ("dark", "light", "both") and mode != self._target_mode:
            self._target_mode = mode
            self.stateChanged.emit()

    @Slot(str)
    def setMonitor(self, mon: str) -> None:
        if mon and mon != self._selected_monitor:
            self._selected_monitor = mon
            self.stateChanged.emit()

    @Slot(str)
    def setFitMode(self, mode: str) -> None:
        if mode in ("fill", "fit", "center") and mode != self._fit_mode:
            self._fit_mode = mode
            self._sync_prefs()
            self.stateChanged.emit()

    @Slot(str)
    def setTransitionKind(self, kind: str) -> None:
        if kind in ("fade", "wipe", "grow") and kind != self._transition:
            self._transition = kind
            self._sync_prefs()
            self.stateChanged.emit()

    @Slot()
    def toggleLockscreenSync(self) -> None:
        self._sync_lockscreen = not self._sync_lockscreen
        self._sync_prefs()
        self.stateChanged.emit()

    @Slot()
    def toggleShuffle(self) -> None:
        self._shuffle = not self._shuffle
        cli = _find_cli()
        if cli and not self._preview_mode:
            subprocess.Popen(
                [cli, "slideshow", "--shuffle", "true" if self._shuffle else "false"],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
        self.stateChanged.emit()

    @Slot()
    def toggleTheme(self) -> None:
        self._is_dark = not self._is_dark
        self.stateChanged.emit()

    @Slot(str, result=str)
    def urlToLocalPath(self, url_str: str) -> str:
        return QUrl(url_str).toLocalFile()

    def _sync_prefs(self) -> None:
        cli = _find_cli()
        if cli and not self._preview_mode:
            subprocess.Popen(
                [
                    cli,
                    "prefs",
                    "--fit",
                    self._fit_mode,
                    "--transition",
                    self._transition,
                    "--sync-lockscreen",
                    "true" if self._sync_lockscreen else "false",
                ],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )

    @Slot()
    def refreshCatalog(self) -> None:
        cli = _find_cli()
        if cli and not self._preview_mode:
            try:
                proc = subprocess.run([cli, "list", "--json"], capture_output=True, text=True, timeout=4, check=False)
                if proc.returncode == 0 and proc.stdout.strip():
                    data = json.loads(proc.stdout)
                    self._dark_wp = str(data.get("dark_wallpaper") or "")
                    self._light_wp = str(data.get("light_wallpaper") or "")
                    self._fit_mode = str(data.get("fit_mode") or "fill")
                    self._transition = str(data.get("transition") or "fade")
                    self._sync_lockscreen = bool(data.get("sync_lockscreen", True))
                    mons = data.get("monitors") or ["All"]
                    self._monitors = [str(m) for m in mons]
                    if self._selected_monitor not in self._monitors:
                        self._selected_monitor = self._monitors[0]
                    ss = data.get("slideshow") or {}
                    self._slideshow_mins = int(ss.get("interval_mins", 30)) if ss.get("enabled") else 0
                    self._shuffle = bool(ss.get("shuffle", False))
                    self._directories = [
                        {"label": Path(str(d)).name or str(d), "path": str(d)}
                        for d in (data.get("directories") or [])
                    ]
                    mapped = []
                    for item in data.get("entries", []):
                        p = str(item.get("path") or "")
                        pp = Path(p)
                        stem = str(item.get("name") or pp.stem)
                        w = int(item.get("width") or 0)
                        h = int(item.get("height") or 0)
                        sz = int(item.get("size_bytes") or 0)
                        mapped.append({
                            "path": p,
                            "url": QUrl.fromLocalFile(p).toString(),
                            "name": stem,
                            "title": _pretty_title(stem, self._is_zh),
                            "filename": pp.name,
                            "collection": str(item.get("collection") or "official"),
                            "tone": str(item.get("tone") or "dark"),
                            "width": w,
                            "height": h,
                            "resolution": f"{w}×{h}" if w > 0 and h > 0 else "HD",
                            "size_text": _format_size(sz),
                            "favorite": bool(item.get("favorite", False)),
                            "active_dark": bool(item.get("active_dark", False)),
                            "active_light": bool(item.get("active_light", False)),
                        })
                    self._entries = mapped
                    self._ensure_selection()
                    self.stateChanged.emit()
                    return
            except (OSError, subprocess.SubprocessError, json.JSONDecodeError):
                pass

        # Fallback direct filesystem scan (repo curated wallpapers + user Wallpapers)
        candidates: list[tuple[str, Path]] = []
        scan_dirs = [
            ("official", Path("/usr/share/nuka/wallpapers")),
            ("official", REPO_ROOT / "assets" / "wallpapers"),
            ("custom", Path.home() / "Pictures" / "Wallpapers"),
        ]
        self._directories = [
            {"label": "Wallpapers", "path": str(REPO_ROOT / "assets" / "wallpapers")},
            {"label": "Pictures", "path": str(Path.home() / "Pictures" / "Wallpapers")},
        ]
        for col, d in scan_dirs:
            if d.is_dir():
                for f in sorted(d.iterdir()):
                    if f.is_file() and f.suffix.lower() in (".jpg", ".jpeg", ".png", ".webp") and "logo" not in f.stem.lower():
                        candidates.append((col, f.resolve()))

        # Order curated official set cleanly: dark trilogy first, light trilogy second
        order_rank = {
            "nuka-obsidian": 0,
            "nuka-monolith-dark": 1,
            "nuka-titanium-dark": 2,
            "nuka-alabaster": 3,
            "nuka-arches-light": 4,
            "nuka-courtyard-light": 5,
        }
        candidates.sort(key=lambda pair: (order_rank.get(pair[1].stem, 50), pair[1].stem))

        seen: set[str] = set()
        mapped = []
        for col, p in candidates:
            sp = str(p)
            if sp in seen:
                continue
            seen.add(sp)
            stem = p.stem
            tone = "light" if any(k in stem.lower() for k in ("light", "alabaster", "arches", "courtyard", "white")) else "dark"
            if not self._dark_wp and stem == "nuka-obsidian":
                self._dark_wp = sp
            if not self._light_wp and stem == "nuka-alabaster":
                self._light_wp = sp
            w, h = _probe_image_dims(p)
            try:
                sz = p.stat().st_size
            except OSError:
                sz = 0
            mapped.append({
                "path": sp,
                "url": QUrl.fromLocalFile(sp).toString(),
                "name": stem,
                "title": _pretty_title(stem, self._is_zh),
                "filename": p.name,
                "collection": col,
                "tone": tone,
                "width": w,
                "height": h,
                "resolution": f"{w}×{h}" if w > 0 and h > 0 else "2560×1440",
                "size_text": _format_size(sz),
                "favorite": stem in ("nuka-obsidian", "nuka-alabaster", "nuka-monolith-dark"),
                "active_dark": sp == self._dark_wp,
                "active_light": sp == self._light_wp,
            })

        if not self._dark_wp:
            for e in mapped:
                if e["tone"] == "dark":
                    self._dark_wp = e["path"]
                    e["active_dark"] = True
                    break
        if not self._light_wp:
            for e in mapped:
                if e["tone"] == "light":
                    self._light_wp = e["path"]
                    e["active_light"] = True
                    break

        self._entries = mapped
        self._ensure_selection()
        self.stateChanged.emit()

    def _ensure_selection(self) -> None:
        paths = {e["path"] for e in self._entries}
        if self._selected_path in paths:
            return
        preferred = self._dark_wp if self._is_dark else self._light_wp
        if preferred in paths:
            self._selected_path = preferred
        elif self._entries:
            self._selected_path = self._entries[0]["path"]

    @Slot(str, str)
    def applyWallpaper(self, path: str, mode: str) -> None:
        if not path:
            return
        apply_mode = mode if mode in ("dark", "light", "both") else self._target_mode
        cli = _find_cli()
        if cli and not self._preview_mode:
            args = [cli, "apply", path, "--mode", apply_mode]
            if self._selected_monitor and self._selected_monitor != "All":
                args += ["--monitor", self._selected_monitor]
            subprocess.Popen(args, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            QTimer.singleShot(280, self.refreshCatalog)
        else:
            if apply_mode in ("dark", "both"):
                self._dark_wp = path
            if apply_mode in ("light", "both"):
                self._light_wp = path
            for e in self._entries:
                e["active_dark"] = e["path"] == self._dark_wp
                e["active_light"] = e["path"] == self._light_wp
            self._selected_path = path
            self.stateChanged.emit()

    @Slot()
    def pickRandom(self) -> None:
        pool = self.entries or self._entries
        if not pool:
            return
        candidates = [e for e in pool if e["path"] != self._selected_path] or pool
        choice = random.choice(candidates)
        self._selected_path = choice["path"]
        self.applyWallpaper(choice["path"], "dark" if self._is_dark else "light")

    @Slot(str)
    def toggleFavorite(self, path: str) -> None:
        cli = _find_cli()
        if cli and not self._preview_mode:
            subprocess.run([cli, "favorite", path], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
            self.refreshCatalog()
        else:
            for e in self._entries:
                if e["path"] == path:
                    e["favorite"] = not e["favorite"]
            self.stateChanged.emit()

    @Slot(str)
    def importWallpaper(self, path: str) -> None:
        cli = _find_cli()
        if cli and path and not self._preview_mode:
            subprocess.run([cli, "import", path], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
            self.refreshCatalog()

    @Slot(str)
    def addFolder(self, path: str) -> None:
        cli = _find_cli()
        if cli and path and not self._preview_mode:
            subprocess.run([cli, "add-folder", path], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
            self.refreshCatalog()
        elif path:
            self._directories.append({"label": Path(path).name or path, "path": path})
            self.stateChanged.emit()

    @Slot()
    def cycleSlideshow(self) -> None:
        cycle = [0, 15, 30, 60]
        idx = cycle.index(self._slideshow_mins) if self._slideshow_mins in cycle else 0
        nxt = cycle[(idx + 1) % len(cycle)]
        self._slideshow_mins = nxt
        cli = _find_cli()
        if cli and not self._preview_mode:
            args = [cli, "slideshow", "--enable", "true" if nxt > 0 else "false"]
            if nxt > 0:
                args += ["--interval-mins", str(nxt)]
            subprocess.Popen(args, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.stateChanged.emit()


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="NukaOS Wallpaper Studio Pro")
    parser.add_argument("--theme", choices=["dark", "light"], default=None)
    parser.add_argument("--lang", default=None)
    args, qt_args = parser.parse_known_args(argv)

    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")
    app = QGuiApplication([sys.argv[0], *qt_args])
    app.setApplicationName("nuka-wallpaper")
    app.setDesktopFileName("nuka-wallpaper")

    bridge = WallpaperStudioBridge(theme_override=args.theme, lang_override=args.lang)
    app.setFont(QFont(bridge.uiFont, 10))

    engine = QQmlApplicationEngine()
    engine.rootContext().setContextProperty("wpBridge", bridge)
    engine.load(QUrl.fromLocalFile(str(SCRIPT_DIR / "qml" / "Main.qml")))
    if not engine.rootObjects():
        return 1
    return app.exec()


if __name__ == "__main__":
    sys.exit(main())
