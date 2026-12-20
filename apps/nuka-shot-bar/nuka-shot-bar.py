#!/usr/bin/env python3
"""NukaOS v2.0 Smart Screenshot Floating Action Bar (Qt6 QML + PySide6).

Ultra-sleek 390x48 liquid-glass floating pill shown right after region capture:
  Copy | Annotate (satty) | OCR Text (tesseract chi_sim+eng) | Ask AI (nuka-ai-drawer)
"""

from __future__ import annotations

import argparse
import atexit
from datetime import datetime
import json
import os
from pathlib import Path
import re
import shutil
import socket
import subprocess
import sys
import tempfile
import threading


def _try_overlayd_fast_path(argv: list[str]) -> int | None:
    if "--standalone" in argv or "-h" in argv or "--help" in argv or not hasattr(socket, "AF_UNIX"):
        return None
    xdg = os.environ.get("XDG_RUNTIME_DIR") or (f"/run/user/{os.getuid()}" if hasattr(os, "getuid") else "")
    sock_path = os.environ.get("NUKA_OVERLAYD_SOCK") or (os.path.join(xdg, "nuka", "overlayd.sock") if xdg else "")
    if not sock_path or not os.path.exists(sock_path):
        return None
    p = argparse.ArgumentParser(add_help=False)
    p.add_argument("image", nargs="?", default="")
    p.add_argument("--theme", choices=["dark", "light"], default=None)
    p.add_argument("--lang", default=None)
    ns, _ = p.parse_known_args(argv)
    payload = {
        "overlay": "shotbar",
        "image": str(Path(ns.image).expanduser().resolve()) if ns.image else "",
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
        sys.exit(_overlayd_rc)

from PySide6.QtCore import Property, QFileSystemWatcher, QObject, QTimer, QUrl, Signal, Slot  # noqa: E402
from PySide6.QtGui import QFont, QFontDatabase, QGuiApplication, QImage  # noqa: E402
from PySide6.QtQml import QQmlApplicationEngine  # noqa: E402

SCRIPT_DIR = Path(__file__).resolve().parent
ICONS_DIR = SCRIPT_DIR / "icons"
NUKA_CONFIG_DIR = Path.home() / ".config" / "nuka"

DARK_PALETTE: dict[str, str] = {
    "glassBg": "#EB14141B",
    "specularBorder": "#323240",
    "innerGlint": "#26FFFFFF",
    "divider": "#2C2C38",
    "btnHover": "#242430",
    "textPrimary": "#F0F0F5",
    "goldBtnStart": "#F0F1F6",
    "goldBtnEnd": "#E4E6EE",
    "goldBtnHoverStart": "#FFFFFF",
    "goldBtnHoverEnd": "#F0F1F6",
    "goldBtnBorder": "#D8DBE6",
    "goldBtnFg": "#101016",
}

LIGHT_PALETTE: dict[str, str] = {
    "glassBg": "#F5FAF8F4",
    "specularBorder": "#DDD9D0",
    "innerGlint": "#B8FFFFFF",
    "divider": "#E2DDD4",
    "btnHover": "#ECE8DF",
    "textPrimary": "#1A191E",
    "goldBtnStart": "#18181F",
    "goldBtnEnd": "#23232E",
    "goldBtnHoverStart": "#262632",
    "goldBtnHoverEnd": "#313140",
    "goldBtnBorder": "#18181F",
    "goldBtnFg": "#FFFFFF",
}

TRANSLATIONS: dict[str, dict[str, str]] = {
    "en": {
        "copy": "Copy",
        "annotate": "Annotate",
        "ocr": "OCR Text",
        "record": "Rec",
        "ask_ai": "Ask AI",
        "notify_app": "Nuka Shot",
        "copied_title": "Screenshot Copied",
        "copied_body": "Image copied to clipboard",
        "ocr_title": "OCR Copied to Clipboard",
        "ocr_empty": "No readable text detected",
        "ocr_missing": "Install tesseract for OCR text extraction",
    },
    "zh": {
        "copy": "复制",
        "annotate": "标注",
        "ocr": "OCR 识字",
        "record": "录屏",
        "ask_ai": "问 AI",
        "notify_app": "Nuka 截图",
        "copied_title": "截图已复制",
        "copied_body": "图片已写入剪贴板",
        "ocr_title": "OCR 文字已复制",
        "ocr_empty": "未识别到可读文字",
        "ocr_missing": "请先安装 tesseract 以启用 OCR 识字",
    },
}

_HEX_COLOR_RE = re.compile(r"#([0-9a-fA-F]{6})\b")


def _recolor_svg_for_light(svg_text: str) -> str:
    def _sub(match: re.Match[str]) -> str:
        hex_val = match.group(1)
        r = int(hex_val[0:2], 16)
        g = int(hex_val[2:4], 16)
        b = int(hex_val[4:6], 16)
        if max(r, g, b) - min(r, g, b) <= 32:
            lum = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0
            if lum >= 0.55:
                return "#2C2B34"
        return match.group(0)

    return _HEX_COLOR_RE.sub(_sub, svg_text)


def _detect_theme_is_dark(override: str | None = None) -> bool:
    if override:
        norm = override.strip().lower()
        if norm in ("dark", "light"):
            return norm == "dark"
    gpui_path = NUKA_CONFIG_DIR / "gpui-theme.json"
    if gpui_path.is_file():
        try:
            data = json.loads(gpui_path.read_text(encoding="utf-8"))
            if isinstance(data, dict):
                if "is_dark" in data:
                    return bool(data["is_dark"])
                mode = str(data.get("mode") or "").strip().lower()
                if mode in ("dark", "light"):
                    return mode == "dark"
        except (OSError, json.JSONDecodeError):
            pass
    state_path = NUKA_CONFIG_DIR / "theme-state.toml"
    if state_path.is_file():
        try:
            text = state_path.read_text(encoding="utf-8")
            m = re.search(r'^\s*mode\s*=\s*["\']?(light|dark)["\']?', text, flags=re.IGNORECASE | re.MULTILINE)
            if m:
                return m.group(1).lower() != "light"
        except OSError:
            pass
    return True


def _detect_locale_is_zh(override: str | None = None) -> bool:
    if override:
        return override.strip().lower().startswith("zh")
    locale_path = NUKA_CONFIG_DIR / "locale.json"
    if locale_path.is_file():
        try:
            data = json.loads(locale_path.read_text(encoding="utf-8"))
            if isinstance(data, dict):
                raw_lang = str(data.get("lang") or data.get("locale") or data.get("language") or "").strip()
                if raw_lang:
                    return raw_lang.lower().startswith("zh")
        except (OSError, json.JSONDecodeError):
            pass
    env_lang = os.environ.get("LC_ALL") or os.environ.get("LC_MESSAGES") or os.environ.get("LANG") or "en_US.UTF-8"
    return env_lang.strip().lower().startswith("zh")


def _resolve_ui_font() -> str:
    if os.name == "nt":
        win_fonts = Path(os.environ.get("WINDIR", r"C:\Windows")) / "Fonts"
        for ttf in ("segoeui.ttf", "seguisb.ttf", "arial.ttf", "msyh.ttc"):
            p = win_fonts / ttf
            if p.exists():
                QFontDatabase.addApplicationFont(str(p))
        available = set(QFontDatabase.families())
        ui_font = next(
            (f for f in ("Inter", "Inter Variable", "Segoe UI", "Microsoft YaHei UI", "Arial") if f in available),
            QGuiApplication.font().family(),
        )
        cjk = [f for f in ("Microsoft YaHei UI", "Microsoft YaHei", "SimHei") if f in available]
        if cjk:
            QFont.insertSubstitutions(ui_font, cjk)
        return ui_font

    available = set(QFontDatabase.families())
    ui_font = next((f for f in ("Inter", "Inter Variable", "Noto Sans", "Sans Serif") if f in available), "Inter")
    cjk = [f for f in ("Noto Sans CJK SC", "WenQuanYi Micro Hei") if f in available]
    if cjk:
        QFont.insertSubstitutions(ui_font, cjk)
    return ui_font


def _notify(app_name: str, title: str, body: str, icon_path: Path | None = None) -> None:
    if os.name != "posix" or not shutil.which("notify-send"):
        return
    cmd = ["notify-send", "-a", app_name]
    if icon_path and icon_path.is_file():
        cmd += ["-i", str(icon_path)]
    cmd += [title, body]
    try:
        subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
    except OSError:
        pass


def _run_tesseract_ocr(image_path: Path, timeout_sec: float = 6.0) -> tuple[bool, str]:
    """Run `tesseract <png> stdout -l chi_sim+eng` with graceful `-l eng` fallback."""
    tess = shutil.which("tesseract")
    if not tess or not image_path.is_file():
        return False, ""
    for lang_arg in ("chi_sim+eng", "eng"):
        try:
            proc = subprocess.run(
                [tess, str(image_path), "stdout", "-l", lang_arg],
                capture_output=True,
                text=True,
                timeout=timeout_sec,
                check=False,
            )
            if proc.returncode == 0:
                return True, proc.stdout.strip()
        except (OSError, subprocess.SubprocessError):
            break
    return True, ""


def _find_ai_drawer_cmd() -> list[str] | None:
    on_path = shutil.which("nuka-ai-drawer")
    if on_path:
        return [on_path]
    for candidate in (
        SCRIPT_DIR.parent / "nuka-ai-drawer" / "nuka-ai-drawer.py",
        Path("/usr/lib/nuka/nuka-ai-drawer/nuka-ai-drawer.py"),
    ):
        if candidate.is_file():
            return [sys.executable, str(candidate)]
    return None


class ShotBarBridge(QObject):
    """Qt/QML controller for the NukaOS Smart Screenshot floating pill."""

    themeChanged = Signal()
    localeChanged = Signal()
    _closeRequested = Signal()
    _clipboardTextRequested = Signal(str)

    def __init__(
        self,
        image_path: Path,
        theme_override: str | None = None,
        lang_override: str | None = None,
        watch_config: bool = True,
        parent: QObject | None = None,
    ) -> None:
        super().__init__(parent)
        self._closeRequested.connect(self.closeWindow)
        self._clipboardTextRequested.connect(self._set_qt_clipboard)
        self._ui_font = _resolve_ui_font()
        self._image_path = image_path.expanduser().resolve() if image_path else Path()
        self._theme_override = theme_override
        self._lang_override = lang_override
        self._is_dark: bool = _detect_theme_is_dark(theme_override)
        self._is_zh: bool = _detect_locale_is_zh(lang_override)

        self._temp_dir: Path | None = None
        self._light_icon_cache: dict[str, str] = {}
        atexit.register(self._cleanup_temp)

        self._watcher: QFileSystemWatcher | None = None
        self._watch_debounce = QTimer(self)
        self._watch_debounce.setSingleShot(True)
        self._watch_debounce.setInterval(80)
        self._watch_debounce.timeout.connect(self._reload_runtime_config)
        if watch_config:
            self._setup_config_watcher()

    def _ensure_temp_dir(self) -> Path:
        if self._temp_dir is None:
            self._temp_dir = Path(tempfile.mkdtemp(prefix="nuka-shot-bar-"))
        return self._temp_dir

    def _cleanup_temp(self) -> None:
        if self._temp_dir is not None and self._temp_dir.exists():
            shutil.rmtree(self._temp_dir, ignore_errors=True)
            self._temp_dir = None

    def _setup_config_watcher(self) -> None:
        self._watcher = QFileSystemWatcher(self)
        self._watcher.directoryChanged.connect(lambda _p: self._watch_debounce.start())
        self._watcher.fileChanged.connect(lambda _p: self._watch_debounce.start())
        self._refresh_watched_paths()

    def _refresh_watched_paths(self) -> None:
        if self._watcher is None:
            return
        targets: list[Path] = [
            NUKA_CONFIG_DIR,
            NUKA_CONFIG_DIR / "gpui-theme.json",
            NUKA_CONFIG_DIR / "theme-state.toml",
            NUKA_CONFIG_DIR / "locale.json",
        ]
        if not NUKA_CONFIG_DIR.exists() and NUKA_CONFIG_DIR.parent.exists():
            targets.append(NUKA_CONFIG_DIR.parent)
        existing = set(self._watcher.directories()) | set(self._watcher.files())
        for path in targets:
            if path.exists():
                p_str = str(path)
                if p_str not in existing:
                    self._watcher.addPath(p_str)

    def _reload_runtime_config(self) -> None:
        self._refresh_watched_paths()
        if self._theme_override is None:
            new_dark = _detect_theme_is_dark(None)
            if new_dark != self._is_dark:
                self._is_dark = new_dark
                self.themeChanged.emit()
        if self._lang_override is None:
            new_zh = _detect_locale_is_zh(None)
            if new_zh != self._is_zh:
                self._is_zh = new_zh
                self.localeChanged.emit()

    def _tr(self, key: str) -> str:
        table = TRANSLATIONS["zh" if self._is_zh else "en"]
        return table.get(key, TRANSLATIONS["en"].get(key, key))

    def _palette(self) -> dict[str, str]:
        return DARK_PALETTE if self._is_dark else LIGHT_PALETTE

    @Property(str, constant=True)
    def uiFont(self) -> str:
        return self._ui_font

    @Property(bool, notify=themeChanged)
    def isDark(self) -> bool:
        return self._is_dark

    @Property(str, notify=themeChanged)
    def themeKey(self) -> str:
        return "dark" if self._is_dark else "light"

    @Property(bool, notify=localeChanged)
    def isZh(self) -> bool:
        return self._is_zh

    @Property(str, notify=localeChanged)
    def langKey(self) -> str:
        return "zh" if self._is_zh else "en"

    @Property("QVariantMap", notify=themeChanged)
    def pal(self) -> dict[str, str]:
        return self._palette()

    @Slot(str, result=str)
    @Slot(str, str, result=str)
    def tr(self, key: str, _lang: str = "") -> str:
        return self._tr(key)

    @Slot(str)
    def setThemeMode(self, mode: str) -> None:
        new_dark = str(mode).strip().lower() != "light"
        if new_dark != self._is_dark:
            self._is_dark = new_dark
            self.themeChanged.emit()

    @Slot(str)
    def setLanguage(self, lang: str) -> None:
        new_zh = str(lang).strip().lower().startswith("zh")
        if new_zh != self._is_zh:
            self._is_zh = new_zh
            self.localeChanged.emit()

    @Slot(str, result=str)
    @Slot(str, str, result=str)
    def iconUrl(self, name: str, _theme_key: str = "") -> str:
        if name == "sparkle":
            themed = ICONS_DIR / f"sparkle-{'dark' if self._is_dark else 'light'}.svg"
            if themed.exists():
                return QUrl.fromLocalFile(str(themed)).toString()
        p = ICONS_DIR / f"{name}.svg"
        if not p.exists():
            return ""
        if self._is_dark:
            return QUrl.fromLocalFile(str(p)).toString()
        cached = self._light_icon_cache.get(name)
        if cached:
            return cached
        out_path = self._ensure_temp_dir() / f"{name}__light.svg"
        try:
            recolored = _recolor_svg_for_light(p.read_text(encoding="utf-8"))
            out_path.write_text(recolored, encoding="utf-8", newline="\n")
            url = QUrl.fromLocalFile(str(out_path)).toString()
            self._light_icon_cache[name] = url
            return url
        except OSError:
            return QUrl.fromLocalFile(str(p)).toString()

    # ── Shot Actions ────────────────────────────────────────────────────────

    @Slot()
    def copyImage(self) -> None:
        if self._image_path.is_file():
            if os.name == "posix" and shutil.which("wl-copy"):
                try:
                    with self._image_path.open("rb") as fh:
                        subprocess.Popen(
                            ["wl-copy", "--type", "image/png"],
                            stdin=fh,
                            stdout=subprocess.DEVNULL,
                            stderr=subprocess.DEVNULL,
                            start_new_session=True,
                        )
                except OSError:
                    pass
            else:
                cb = QGuiApplication.clipboard()
                img = QImage(str(self._image_path))
                if cb is not None and not img.isNull():
                    cb.setImage(img)
            _notify(
                self._tr("notify_app"),
                self._tr("copied_title"),
                self._tr("copied_body"),
                self._image_path,
            )
        self.closeWindow()

    @Slot()
    def annotateImage(self) -> None:
        if self._image_path.is_file():
            shots_dir = Path.home() / "Pictures" / "Screenshots"
            shots_dir.mkdir(parents=True, exist_ok=True)
            stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
            out_file = shots_dir / f"nuka-{stamp}.png"

            satty_bin = shutil.which("satty")
            if satty_bin:
                try:
                    subprocess.Popen(
                        [
                            satty_bin,
                            "--filename",
                            str(self._image_path),
                            "--output-filename",
                            str(out_file),
                            "--copy-command",
                            "wl-copy",
                        ],
                        stdout=subprocess.DEVNULL,
                        stderr=subprocess.DEVNULL,
                        start_new_session=True,
                    )
                except OSError:
                    pass
            elif os.name == "posix" and shutil.which("xdg-open"):
                try:
                    subprocess.Popen(
                        ["xdg-open", str(self._image_path)],
                        stdout=subprocess.DEVNULL,
                        stderr=subprocess.DEVNULL,
                        start_new_session=True,
                    )
                except OSError:
                    pass
        self.closeWindow()

    @Slot(str)
    def _set_qt_clipboard(self, val: str) -> None:
        cb = QGuiApplication.clipboard()
        if cb is not None:
            cb.setText(val)

    @Slot()
    def ocrText(self) -> None:
        img_path = self._image_path
        app_name = self._tr("notify_app")
        ocr_lbl = self._tr("ocr")
        ocr_missing = self._tr("ocr_missing")
        ocr_title = self._tr("ocr_title")
        ocr_empty = self._tr("ocr_empty")

        def _worker() -> None:
            if not img_path.is_file():
                self._closeRequested.emit()
                return
            has_tess, text = _run_tesseract_ocr(img_path, timeout_sec=8.0)
            if not has_tess:
                _notify(app_name, ocr_lbl, ocr_missing)
            elif text:
                if os.name == "posix" and shutil.which("wl-copy"):
                    try:
                        proc = subprocess.Popen(
                            ["wl-copy"],
                            stdin=subprocess.PIPE,
                            stdout=subprocess.DEVNULL,
                            stderr=subprocess.DEVNULL,
                            start_new_session=True,
                        )
                        if proc.stdin is not None:
                            proc.stdin.write(text.encode("utf-8"))
                            proc.stdin.close()
                    except OSError:
                        pass
                else:
                    self._clipboardTextRequested.emit(text)
                compact = re.sub(r"\s+", " ", text).strip()
                snippet = compact[:150] + ("…" if len(compact) > 150 else "")
                _notify(app_name, ocr_title, snippet)
            else:
                _notify(app_name, ocr_lbl, ocr_empty)
            self._closeRequested.emit()

        threading.Thread(target=_worker, daemon=True).start()

    @Slot()
    def recordRegion(self) -> None:
        exe = shutil.which("nuka-capture")
        if exe:
            try:
                kwargs: dict = {"stdout": subprocess.DEVNULL, "stderr": subprocess.DEVNULL}
                if os.name == "posix":
                    kwargs["start_new_session"] = True
                subprocess.Popen([exe, "record", "toggle", "region"], **kwargs)
            except OSError:
                pass
        self.closeWindow()

    @Slot()
    def askAi(self) -> None:
        img_path = self._image_path

        def _worker() -> None:
            if img_path.is_file():
                _ok, ocr = _run_tesseract_ocr(img_path, timeout_sec=4.0)
                cmd_base = _find_ai_drawer_cmd()
                if cmd_base:
                    cmd = [*cmd_base, "--image", str(img_path), "--ocr", ocr]
                    try:
                        kwargs: dict = {"stdout": subprocess.DEVNULL, "stderr": subprocess.DEVNULL}
                        if os.name == "posix":
                            kwargs["start_new_session"] = True
                        subprocess.Popen(cmd, **kwargs)
                    except OSError:
                        pass
            self._closeRequested.emit()

        threading.Thread(target=_worker, daemon=True).start()

    @Slot()
    def closeWindow(self) -> None:
        app = QGuiApplication.instance()
        if app is not None:
            app.quit()


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="NukaOS Smart Screenshot Action Bar")
    parser.add_argument("image", nargs="?", default="", help="Captured screenshot PNG path")
    parser.add_argument("--theme", choices=["dark", "light"], default=None, help="Override theme polarity")
    parser.add_argument("--lang", default=None, help="Override UI language (en|zh)")
    parser.add_argument("--standalone", action="store_true", help="Bypass nuka-overlayd and launch standalone")
    args, qt_args = parser.parse_known_args(argv)

    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")
    app = QGuiApplication([sys.argv[0], *qt_args])
    app.setApplicationName("nuka-shot-bar")
    app.setDesktopFileName("nuka-shot-bar")
    app.setOrganizationName("NukaOS")

    bridge = ShotBarBridge(
        image_path=Path(args.image) if args.image else Path(),
        theme_override=args.theme,
        lang_override=args.lang,
    )
    app.setFont(QFont(bridge.uiFont, 10))

    engine = QQmlApplicationEngine()
    engine.rootContext().setContextProperty("shot", bridge)
    engine.load(QUrl.fromLocalFile(str(SCRIPT_DIR / "qml" / "Main.qml")))
    if not engine.rootObjects():
        return 1
    return app.exec()


if __name__ == "__main__":
    sys.exit(main())
