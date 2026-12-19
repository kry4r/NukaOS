#!/usr/bin/env python3
"""NukaOS v2.1 Resident Zero-Latency (<15ms) Wayland Qt6/QML Overlay Daemon.

Maintains a single resident `QGuiApplication` + shared `QQmlEngine` with all four
instant NukaOS overlays pre-warmed as hidden `ApplicationWindow` instances:
  - `quicklook` (`apps/nuka-quicklook/qml/Main.qml`)
  - `shotbar`   (`apps/nuka-shot-bar/qml/Main.qml`)
  - `approval`  (`apps/nuka-approval-ui/qml/Main.qml`)
  - `aidrawer`  (`apps/nuka-ai-drawer/qml/Main.qml`)

Listens on `$XDG_RUNTIME_DIR/nuka/overlayd.sock` (newline-delimited JSON over UDS
via `QLocalServer`). Showing any overlay only updates bridge properties and raises
the pre-warmed window (<15ms), and dismissing hides it back to standby without
restarting the Qt/QML engine.
"""

from __future__ import annotations

import argparse
from collections import deque
from dataclasses import dataclass
import importlib.util
import json
import os
from pathlib import Path
import secrets
import shutil
import signal
import subprocess
import sys
import threading
from types import ModuleType
from typing import Any, Callable

os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")

from PySide6.QtCore import (  # noqa: E402
    Property,
    QCoreApplication,
    QEvent,
    QFileSystemWatcher,
    QMetaObject,
    QObject,
    QProcess,
    Qt,
    QTimer,
    QUrl,
    Signal,
    Slot,
)
from PySide6.QtGui import QFont, QGuiApplication, QWindow  # noqa: E402
from PySide6.QtNetwork import QLocalServer, QLocalSocket  # noqa: E402
from PySide6.QtQml import QQmlComponent, QQmlContext, QQmlEngine  # noqa: E402
from PySide6.QtQuick import QQuickItem  # noqa: E402

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parent.parent
OVERLAY_ORDER = ("quicklook", "shotbar", "approval", "aidrawer")

APP_SPECS: dict[str, tuple[str, str, str]] = {
    "quicklook": ("nuka-quicklook", "nuka_quicklook", "ql"),
    "shotbar": ("nuka-shot-bar", "nuka_shot_bar", "shot"),
    "approval": ("nuka-approval-ui", "nuka_approval_ui", "approvalBridge"),
    "aidrawer": ("nuka-ai-drawer", "nuka_ai_drawer", "aiBridge"),
}


def default_socket_path() -> str:
    override = os.environ.get("NUKA_OVERLAYD_SOCK", "").strip()
    if override:
        return override
    xdg = os.environ.get("XDG_RUNTIME_DIR", "").strip()
    if not xdg and hasattr(os, "getuid"):
        xdg = f"/run/user/{os.getuid()}"
    if xdg:
        return str(Path(xdg) / "nuka" / "overlayd.sock")
    return "nuka-overlayd"


def resolve_app_dir(app_name: str) -> Path:
    """Resolve overlay app directory from sibling dev tree or `/usr/lib/nuka/<app>`."""
    candidates = [
        SCRIPT_DIR.parent / app_name,
        Path("/usr/lib/nuka") / app_name,
    ]
    for candidate in candidates:
        if (candidate / "qml" / "Main.qml").is_file() and (candidate / f"{app_name}.py").is_file():
            return candidate
    searched = ", ".join(str(c) for c in candidates)
    raise FileNotFoundError(f"Unable to locate overlay '{app_name}' (searched: {searched})")


def load_overlay_module(module_name: str, app_dir: Path, app_name: str) -> ModuleType:
    """Import an overlay `.py` module cleanly without executing its `__main__` block."""
    existing = sys.modules.get(module_name)
    if existing is not None:
        return existing
    script_path = app_dir / f"{app_name}.py"
    spec = importlib.util.spec_from_file_location(module_name, script_path)
    if spec is None or spec.loader is None:
        raise ImportError(f"Could not create module spec for {script_path}")
    mod = importlib.util.module_from_spec(spec)
    sys.modules[module_name] = mod
    spec.loader.exec_module(mod)
    return mod


def _iter_quick_items(root: QQuickItem | None) -> list[QQuickItem]:
    if root is None:
        return []
    out: list[QQuickItem] = []
    stack: list[QQuickItem] = [root]
    while stack:
        item = stack.pop()
        out.append(item)
        stack.extend(item.childItems())
    return out


def _reset_window_text_inputs(win: QWindow | None, focus_first: bool = False) -> None:
    if win is None or not hasattr(win, "contentItem"):
        return
    focused = False
    for item in _iter_quick_items(win.contentItem()):
        cls_name = item.metaObject().className()
        if "TextInput" in cls_name or "TextEdit" in cls_name:
            item.setProperty("text", "")
            if focus_first and not focused and item.isVisible():
                item.forceActiveFocus()
                focused = True


def _repaint_window_canvases(win: QWindow | None) -> None:
    if win is None or not hasattr(win, "contentItem"):
        return
    for item in _iter_quick_items(win.contentItem()):
        if "Canvas" in item.metaObject().className():
            QMetaObject.invokeMethod(item, "requestPaint", Qt.ConnectionType.DirectConnection)


class _HideOnCloseFilter(QObject):
    """Intercept window close events so pre-warmed overlays hide instead of dying."""

    def __init__(
        self,
        name: str,
        is_shutting_down: Callable[[], bool],
        on_close: Callable[[str], None],
        parent: QObject | None = None,
    ) -> None:
        super().__init__(parent)
        self._name = name
        self._is_shutting_down = is_shutting_down
        self._on_close = on_close

    def eventFilter(self, obj: QObject, event: QEvent) -> bool:
        if event.type() == QEvent.Type.Close and not self._is_shutting_down():
            event.ignore()
            self._on_close(self._name)
            return True
        return super().eventFilter(obj, event)


def _make_quicklook_bridge(
    ql_mod: ModuleType,
    hide_cb: Callable[[], None],
    open_ai_cb: Callable[..., None],
    watch_config: bool,
) -> QObject:
    class ResidentQuickLookBridge(ql_mod.QuickLookBridge):  # type: ignore[misc]
        def __init__(self) -> None:
            self._hide_cb = hide_cb
            self._open_ai_cb = open_ai_cb
            self._standby_init = True
            super().__init__(
                target_path=Path(),
                theme_override=None,
                lang_override=None,
                watch_config=watch_config,
            )
            self._standby_init = False

        @Slot(str)
        def loadFile(self, path_str: str) -> None:
            if getattr(self, "_standby_init", False):
                self._target_path = Path()
                self._preview_mode = "info"
                self._file_name = ""
                self._file_icon = "file"
                self._meta_chip = ""
                self._info_rows = []
                return
            super().loadFile(path_str)

        def configure(
            self,
            file_path: str,
            theme: str | None = None,
            lang: str | None = None,
        ) -> None:
            norm_theme = theme.strip().lower() if isinstance(theme, str) and theme.strip() else None
            if norm_theme not in ("dark", "light"):
                norm_theme = None
            norm_lang = lang.strip() if isinstance(lang, str) and lang.strip() else None

            self._theme_override = norm_theme
            self._lang_override = norm_lang

            desired_dark = ql_mod._detect_theme_is_dark(norm_theme)
            desired_zh = ql_mod._detect_locale_is_zh(norm_lang)
            theme_changed = desired_dark != self._is_dark
            lang_changed = desired_zh != self._is_zh
            self._is_dark = desired_dark
            self._is_zh = desired_zh

            self._path_copied = False
            self._zoom_actual = False
            self.loadFile(file_path)
            if theme_changed:
                self.themeChanged.emit()
            if lang_changed:
                self.localeChanged.emit()
            self.uiStateChanged.emit()

        @Slot()
        def askAi(self) -> None:
            if self._target_path and str(self._target_path):
                self._open_ai_cb(file=str(self._target_path))

        @Slot()
        def closeWindow(self) -> None:
            self._hide_cb()

    return ResidentQuickLookBridge()


def _make_shotbar_bridge(
    shot_mod: ModuleType,
    hide_cb: Callable[[], None],
    open_ai_cb: Callable[..., None],
    watch_config: bool,
) -> QObject:
    class ResidentShotBarBridge(shot_mod.ShotBarBridge):  # type: ignore[misc]
        _ocrReady = Signal(str, str)

        def __init__(self) -> None:
            self._hide_cb = hide_cb
            self._open_ai_cb = open_ai_cb
            super().__init__(
                image_path=Path(),
                theme_override=None,
                lang_override=None,
                watch_config=watch_config,
            )
            self._ocrReady.connect(self._open_ai_after_ocr)

        @Slot(str, str)
        def _open_ai_after_ocr(self, image_path: str, ocr: str) -> None:
            self._open_ai_cb(image=image_path, ocr=ocr)

        def configure(
            self,
            image_path: str,
            theme: str | None = None,
            lang: str | None = None,
        ) -> None:
            self._image_path = Path(image_path).expanduser().resolve() if image_path else Path()
            norm_theme = theme.strip().lower() if isinstance(theme, str) and theme.strip() else None
            if norm_theme not in ("dark", "light"):
                norm_theme = None
            norm_lang = lang.strip() if isinstance(lang, str) and lang.strip() else None

            self._theme_override = norm_theme
            self._lang_override = norm_lang

            desired_dark = shot_mod._detect_theme_is_dark(norm_theme)
            desired_zh = shot_mod._detect_locale_is_zh(norm_lang)
            if desired_dark != self._is_dark:
                self._is_dark = desired_dark
                self.themeChanged.emit()
            if desired_zh != self._is_zh:
                self._is_zh = desired_zh
                self.localeChanged.emit()

        @Slot()
        def askAi(self) -> None:
            img_path = self._image_path
            self.closeWindow()
            if img_path.is_file():
                def _ocr_worker() -> None:
                    _ok, ocr = shot_mod._run_tesseract_ocr(img_path, timeout_sec=4.0)
                    self._ocrReady.emit(str(img_path), ocr)

                threading.Thread(target=_ocr_worker, daemon=True).start()

        @Slot()
        def closeWindow(self) -> None:
            self._hide_cb()

    return ResidentShotBarBridge()


class ResidentApprovalBridge(QObject):
    """Dynamic-notify approval controller for pre-warmed `nuka-approval-ui/qml/Main.qml`.

    Replaces the standalone `ApprovalBridge`'s `constant=True` request properties with
    `notify=requestChanged` so a single pre-warmed QQuickWindow updates instantaneously
    across consecutive approval prompts with zero QML warnings.
    """

    themeChanged = Signal()
    paletteChanged = Signal()
    stateChanged = Signal()
    requestChanged = Signal()
    decisionMade = Signal(bool, str)

    def __init__(
        self,
        appr_mod: ModuleType,
        ui_font: str,
        mono_font: str,
        watch_config: bool = True,
        parent: QObject | None = None,
    ) -> None:
        super().__init__(parent)
        self._mod = appr_mod
        self._ui_font = ui_font
        self._mono_font = mono_font
        self._theme_override: str | None = None
        self._lang_override: str | None = None
        self._is_dark: bool = appr_mod._detect_is_dark(None)
        self._is_zh: bool = appr_mod._detect_is_zh(None)

        self._tier: str = "tier2"
        self._source: str = "OpenCode (ACP)"
        self._action: str = "Modify system configuration"
        self._guard: str = "Snapper pre-snapshot"
        self._diff_lines: list[dict[str, str]] = []
        self._require_auth: bool = True
        self._has_fingerprint: bool = appr_mod._detect_enrolled_fingerprint()
        self._real_fingerprint: bool = self._has_fingerprint
        self._password: str = ""
        self._error_msg: str = ""
        self._decision: dict[str, Any] = {
            "approved": False,
            "method": "denied",
            "auth_method": "none",
            "password": "",
            "reason": "cancelled",
        }

        self._watcher: QFileSystemWatcher | None = None
        if watch_config:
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

    def _on_fs_changed(self, _path: str) -> None:
        new_dark = self._mod._detect_is_dark(self._theme_override)
        new_zh = self._mod._detect_is_zh(self._lang_override)
        if new_dark != self._is_dark or new_zh != self._is_zh:
            self._is_dark = new_dark
            self._is_zh = new_zh
            self.paletteChanged.emit()
            self.themeChanged.emit()

    def configure(
        self,
        request: dict[str, Any] | None,
        theme: str | None = None,
        lang: str | None = None,
    ) -> None:
        req = request if isinstance(request, dict) else {}
        norm_theme = theme.strip().lower() if isinstance(theme, str) and theme.strip() else None
        if norm_theme not in ("dark", "light"):
            norm_theme = None
        norm_lang = lang.strip().lower() if isinstance(lang, str) and lang.strip() else None
        if norm_lang not in ("en", "zh"):
            norm_lang = None

        self._theme_override = norm_theme
        self._lang_override = norm_lang
        self._is_dark = self._mod._detect_is_dark(norm_theme)
        self._is_zh = self._mod._detect_is_zh(norm_lang)

        tier_raw = str(req.get("tier") or "tier2").strip().lower()
        self._tier = "tier1" if tier_raw.startswith("tier1") else "tier2"
        self._source = str(req.get("source") or req.get("actor") or "OpenCode (ACP)")
        self._action = str(
            req.get("action")
            or req.get("summary")
            or req.get("action_name")
            or "Modify system configuration"
        )
        if "guard" in req and req["guard"]:
            self._guard = str(req["guard"])
        elif req.get("requires_pre_snapshot"):
            self._guard = "Snapper pre-snapshot"
        elif self._tier == "tier1":
            self._guard = "Human-in-the-Loop Audit"
        else:
            self._guard = "Snapper pre-snapshot"

        diff_raw = req.get("diff")
        if diff_raw is None:
            diff_raw = req.get("diff_preview") or ""
        self._diff_lines = self._mod.ApprovalBridge._parse_diff(str(diff_raw))
        self._require_auth = bool(req.get("require_auth", self._tier == "tier2"))
        if "has_fingerprint" in req:
            self._has_fingerprint = bool(req["has_fingerprint"])
        elif "preview_fingerprint" in req:
            self._has_fingerprint = bool(req["preview_fingerprint"])
        else:
            self._has_fingerprint = self._real_fingerprint

        self._password = ""
        self._error_msg = ""
        self._decision = {
            "approved": False,
            "method": "denied",
            "auth_method": "none",
            "password": "",
            "reason": "cancelled",
            "tier": self._tier,
            "source": self._source,
            "action": self._action,
        }

        self.requestChanged.emit()
        self.stateChanged.emit()
        self.paletteChanged.emit()
        self.themeChanged.emit()

    @property
    def has_real_fingerprint(self) -> bool:
        return self._real_fingerprint and self._has_fingerprint

    @Property(bool, notify=paletteChanged)
    def isDark(self) -> bool:
        return self._is_dark

    @Property(bool, notify=paletteChanged)
    def isZh(self) -> bool:
        return self._is_zh

    @Property(str, constant=True)
    def uiFont(self) -> str:
        return self._ui_font

    @Property(str, constant=True)
    def monoFont(self) -> str:
        return self._mono_font

    @Property(str, notify=requestChanged)
    def tierBadge(self) -> str:
        if self._tier == "tier1":
            return "TIER 1 · 审计" if self._is_zh else "TIER 1 · AUDIT"
        return "TIER 2 · 快照护栏" if self._is_zh else "TIER 2 · SNAPSHOT"

    @Property(str, notify=requestChanged)
    def sourceText(self) -> str:
        return self._source

    @Property(str, notify=requestChanged)
    def actionText(self) -> str:
        return self._action

    @Property(str, notify=requestChanged)
    def guardText(self) -> str:
        return self._guard

    @Property("QVariantList", notify=requestChanged)
    def diffLines(self) -> list[dict[str, str]]:
        return self._diff_lines

    @Property(bool, notify=requestChanged)
    def requireAuth(self) -> bool:
        return self._require_auth

    @Property(bool, notify=requestChanged)
    def hasFingerprint(self) -> bool:
        return self._has_fingerprint

    @Property(str, notify=stateChanged)
    def errorMsg(self) -> str:
        return self._error_msg

    @Property(str, notify=paletteChanged)
    def bgCard(self) -> str:
        return "#F213131A" if self._is_dark else "#F6FAFAFC"

    @Property(str, notify=paletteChanged)
    def bgSurface(self) -> str:
        return "#1B1C24" if self._is_dark else "#F1F2F6"

    @Property(str, notify=paletteChanged)
    def bgInput(self) -> str:
        return "#0F1016" if self._is_dark else "#FFFFFF"

    @Property(str, notify=paletteChanged)
    def accentBar(self) -> str:
        if self._tier == "tier1":
            return "#6D94B8" if self._is_dark else "#3C648A"
        return "#D9944A" if self._is_dark else "#C2782A"

    @Property(str, notify=paletteChanged)
    def btnPrimaryBg(self) -> str:
        return "#F0F0F5" if self._is_dark else "#18181F"

    @Property(str, notify=paletteChanged)
    def btnPrimaryFg(self) -> str:
        return "#101016" if self._is_dark else "#FFFFFF"

    @Property(str, notify=paletteChanged)
    def borderSubtle(self) -> str:
        return "#2A2B37" if self._is_dark else "#DADCE4"

    @Property(str, notify=paletteChanged)
    def badgeBg(self) -> str:
        return "#1A2622" if self._is_dark else "#E7F4EE"

    @Property(str, notify=paletteChanged)
    def badgeFg(self) -> str:
        return "#56B08E" if self._is_dark else "#267859"

    @Property(str, notify=paletteChanged)
    def borderGold(self) -> str:
        return "#6D94B8" if self._is_dark else "#3C648A"

    @Property(str, notify=paletteChanged)
    def goldFg(self) -> str:
        return "#101016" if self._is_dark else "#FFFFFF"

    @Property(str, notify=paletteChanged)
    def goldTint(self) -> str:
        return "#1B232D" if self._is_dark else "#E9F0F7"

    @Property(str, notify=paletteChanged)
    def textPrimary(self) -> str:
        return "#F2F2F4" if self._is_dark else "#121216"

    @Property(str, notify=paletteChanged)
    def textSecondary(self) -> str:
        return "#B2B2C0" if self._is_dark else "#4A4A58"

    @Property(str, notify=paletteChanged)
    def textMuted(self) -> str:
        return "#8A8A9A" if self._is_dark else "#666674"

    @Property(str, notify=paletteChanged)
    def diffAddBg(self) -> str:
        return "#14261B" if self._is_dark else "#E6F4EA"

    @Property(str, notify=paletteChanged)
    def diffAddFg(self) -> str:
        return "#7FD192" if self._is_dark else "#1E6B38"

    @Property(str, notify=paletteChanged)
    def diffDelBg(self) -> str:
        return "#2A1518" if self._is_dark else "#FBE9EB"

    @Property(str, notify=paletteChanged)
    def diffDelFg(self) -> str:
        return "#F08A8A" if self._is_dark else "#A83232"

    @Property(str, notify=paletteChanged)
    def wallpaperUrl(self) -> str:
        fname = "nuka-obsidian.jpg" if self._is_dark else "nuka-alabaster.jpg"
        for base in (REPO_ROOT / "assets" / "wallpapers", Path("/usr/share/nuka/wallpapers")):
            wp = base / fname
            if wp.is_file():
                return QUrl.fromLocalFile(str(wp)).toString()
        return ""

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

    @Property(str, notify=paletteChanged)
    def glassMip4Url(self) -> str:
        return self._glass_asset("mip4.jpg")

    @Property(str, notify=paletteChanged)
    def glassMip8Url(self) -> str:
        return self._glass_asset("mip8.jpg")

    @Property(str, notify=paletteChanged)
    def glassMip16Url(self) -> str:
        return self._glass_asset("mip16.jpg")

    @Property(str, notify=paletteChanged)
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
        # Fingerprint approval arrives via approveFingerprint() only after real fprintd-verify match.
        # Clicking Allow directly while require_auth is true must always require a non-empty password.
        if self._require_auth and not self._password:
            self._error_msg = (
                "请输入密码或轻触指纹传感器"
                if (self._is_zh and self._has_fingerprint)
                else (
                    "请输入密码以确认授权"
                    if self._is_zh
                    else (
                        "Enter password or touch fingerprint sensor"
                        if self._has_fingerprint
                        else "Password required for Tier 2 action"
                    )
                )
            )
            self.stateChanged.emit()
            return
        pwd = self._password
        method = "password" if pwd else "confirm"
        self._decision = {
            "approved": True,
            "method": method,
            "auth_method": method,
            "password": pwd,
            "nonce": secrets.token_hex(12),
            "tier": self._tier,
            "source": self._source,
            "action": self._action,
        }
        self._password = ""
        self.decisionMade.emit(True, method)

    @Slot()
    def approveFingerprint(self) -> None:
        self._decision = {
            "approved": True,
            "method": "fingerprint",
            "auth_method": "fingerprint",
            "password": "",
            "nonce": secrets.token_hex(12),
            "tier": self._tier,
            "source": self._source,
            "action": self._action,
        }
        self._password = ""
        self.decisionMade.emit(True, "fingerprint")

    @Slot()
    @Slot(str)
    def deny(self, reason: str = "user_denied") -> None:
        self._decision = {
            "approved": False,
            "method": "denied",
            "auth_method": "none",
            "password": "",
            "reason": reason or "user_denied",
            "tier": self._tier,
            "source": self._source,
            "action": self._action,
        }
        self._password = ""
        self.decisionMade.emit(False, reason or "user_denied")

    def decision_payload(self) -> dict[str, Any]:
        return dict(self._decision)


def _make_aidrawer_bridge(
    ai_mod: ModuleType,
    ui_font: str,
    mono_font: str,
) -> QObject:
    class ResidentAiDrawerBridge(ai_mod.AiDrawerBridge):  # type: ignore[misc]
        _contextReady = Signal(str, str)

        def __init__(self) -> None:
            super().__init__(
                ui_font=ui_font,
                mono_font=mono_font,
                theme_override=None,
                lang_override=None,
                preview_demo=False,
            )
            self._contextReady.connect(self._apply_async_context)
            self._poll_timer.stop()

        @Slot(str, str)
        def _apply_async_context(self, label: str, snapshot_json: str) -> None:
            try:
                snapshot = json.loads(snapshot_json) if snapshot_json else {}
            except json.JSONDecodeError:
                snapshot = {}
            if isinstance(snapshot, dict):
                self._context_label = label
                self._context_snapshot = snapshot
                self.contextChanged.emit()

        def refresh_context_async(self) -> None:
            def _worker() -> None:
                label, snap = ai_mod._fetch_context_summary()
                try:
                    snap_json = json.dumps(snap, ensure_ascii=False)
                except (TypeError, ValueError):
                    snap_json = "{}"
                self._contextReady.emit(label, snap_json)

            threading.Thread(target=_worker, daemon=True).start()

        def set_poll_active(self, active: bool) -> None:
            if active or self._busy or self._installing_orca:
                if not self._poll_timer.isActive():
                    self._poll_timer.start()
            elif self._poll_timer.isActive():
                self._poll_timer.stop()

        @Slot(str, result=bool)
        def sendPrompt(self, text: str) -> bool:
            self.set_poll_active(True)
            return super().sendPrompt(text)

        @Slot()
        def installOrca(self) -> None:
            self.set_poll_active(True)
            super().installOrca()

        def configure(
            self,
            prompt: str = "",
            image: str = "",
            file: str = "",
            ocr: str = "",
            incident: str = "",
            theme: str | None = None,
            lang: str | None = None,
            reset: bool = False,
        ) -> None:
            norm_theme = theme.strip().lower() if isinstance(theme, str) and theme.strip() else None
            if norm_theme not in ("dark", "light"):
                norm_theme = None
            norm_lang = lang.strip().lower() if isinstance(lang, str) and lang.strip() else None
            if norm_lang not in ("en", "zh"):
                norm_lang = None

            self._theme_override = norm_theme
            self._lang_override = norm_lang
            new_dark = ai_mod._detect_is_dark(norm_theme)
            new_zh = ai_mod._detect_is_zh(norm_lang)
            theme_changed = (new_dark != self._is_dark) or (new_zh != self._is_zh)
            self._is_dark = new_dark
            self._is_zh = new_zh

            self._attached_image = image
            self._attached_file = file
            self._attached_ocr = ocr
            self._attached_incident = incident
            self._context_active = True

            if reset:
                self._messages = []

            if incident or image or file:
                parts: list[str] = []
                if incident:
                    parts.append(f"Incident: {incident}")
                if file:
                    parts.append(Path(file).name)
                if ocr:
                    parts.append(ocr[:180])
                img_url = QUrl.fromLocalFile(image).toString() if image and Path(image).is_file() else ""
                img_name = Path(image).name if image else (Path(file).name if file else "")
                self._messages.append({
                    "role": "user",
                    "text": prompt or (" · ".join(parts) if parts else "Context attached"),
                    "richText": "",
                    "image": img_url,
                    "imageName": img_name,
                    "code": "",
                    "codeStatus": "",
                    "guardFile": "",
                    "guardPatch": "",
                    "guardStatus": "",
                })
                self._rebuild_rich_text()
                self.messagesChanged.emit()
            elif prompt:
                QTimer.singleShot(25, lambda p=prompt: self.sendPrompt(p))
            elif theme_changed:
                self._rebuild_rich_text()
                self.messagesChanged.emit()

            if theme_changed:
                self.themeChanged.emit()
            self.contextChanged.emit()
            self.set_poll_active(True)
            self.refresh_context_async()
            if (not self._orca_available or not self._orca_running) and not self._installing_orca:
                self.refreshBackends()

    return ResidentAiDrawerBridge()


@dataclass
class _PendingApproval:
    request: dict[str, Any]
    theme: str | None
    lang: str | None
    client: QLocalSocket
    timer: QTimer | None = None


class OverlayDaemon(QObject):
    """Resident multi-overlay manager backed by one shared `QQmlEngine` and `QLocalServer`."""

    def __init__(
        self,
        socket_path: str,
        watch_config: bool = True,
        parent: QObject | None = None,
    ) -> None:
        super().__init__(parent)
        self._socket_path = socket_path
        self._watch_config = watch_config
        self._shutting_down = False
        self._last_shown: str | None = None

        self.qml_warnings: list[str] = []
        self._engine = QQmlEngine(self)
        self._engine.warnings.connect(self._on_qml_warnings)
        self._engine.quit.connect(self._on_qml_quit)
        self._engine.exit.connect(lambda _code: self._on_qml_quit())

        self._modules: dict[str, ModuleType] = {}
        self._contexts: dict[str, QQmlContext] = {}
        self._components: dict[str, QQmlComponent] = {}
        self._bridges: dict[str, QObject] = {}
        self._windows: dict[str, QWindow] = {}
        self._filters: dict[str, _HideOnCloseFilter] = {}

        self._client_buffers: dict[QLocalSocket, bytearray] = {}
        self._approval_queue: deque[_PendingApproval] = deque()
        self._active_approval: _PendingApproval | None = None
        self._fprint_proc: QProcess | None = None

        self._server = QLocalServer(self)
        self._server.newConnection.connect(self._on_new_connection)

    @property
    def engine(self) -> QQmlEngine:
        return self._engine

    @property
    def server_name(self) -> str:
        return self._server.serverName()

    @property
    def prewarmed_names(self) -> list[str]:
        return [name for name in OVERLAY_ORDER if name in self._windows]

    def get_bridge(self, name: str) -> QObject:
        return self._bridges[name]

    def get_window(self, name: str) -> QWindow:
        return self._windows[name]

    def _on_qml_warnings(self, warnings: list[Any]) -> None:
        for w in warnings:
            text = w.toString()
            self.qml_warnings.append(text)
            print(f"[nuka-overlayd] QML warning: {text}", file=sys.stderr)

    def _on_qml_quit(self) -> None:
        if self._shutting_down:
            return
        # `nuka-ai-drawer/qml/Main.qml` calls `Qt.quit()` on Escape / Close button.
        ai_win = self._windows.get("aidrawer")
        if ai_win is not None and ai_win.isVisible():
            self.hide_overlay("aidrawer")
            return
        if self._last_shown and self._last_shown in self._windows:
            self.hide_overlay(self._last_shown)
            return
        for name in OVERLAY_ORDER:
            win = self._windows.get(name)
            if win is not None and win.isVisible():
                self.hide_overlay(name)
                return

    def prewarm_all(self) -> None:
        """Load and instantiate all 4 overlay QML trees hidden in the shared `QQmlEngine`."""
        app_dirs: dict[str, Path] = {}
        for overlay_key in OVERLAY_ORDER:
            app_name, mod_name, _ctx_prop = APP_SPECS[overlay_key]
            app_dir = resolve_app_dir(app_name)
            app_dirs[overlay_key] = app_dir
            self._modules[overlay_key] = load_overlay_module(mod_name, app_dir, app_name)

        ql_mod = self._modules["quicklook"]
        shot_mod = self._modules["shotbar"]
        appr_mod = self._modules["approval"]
        ai_mod = self._modules["aidrawer"]

        ui_font, mono_font = ql_mod._resolve_fonts()
        app = QGuiApplication.instance()
        if app is not None:
            app.setFont(QFont(ui_font, 10))

        self._bridges["quicklook"] = _make_quicklook_bridge(
            ql_mod,
            hide_cb=lambda: self.hide_overlay("quicklook"),
            open_ai_cb=self.show_aidrawer,
            watch_config=self._watch_config,
        )
        self._bridges["shotbar"] = _make_shotbar_bridge(
            shot_mod,
            hide_cb=lambda: self.hide_overlay("shotbar"),
            open_ai_cb=self.show_aidrawer,
            watch_config=self._watch_config,
        )
        appr_bridge = ResidentApprovalBridge(
            appr_mod,
            ui_font=ui_font,
            mono_font=mono_font,
            watch_config=self._watch_config,
            parent=self,
        )
        appr_bridge.decisionMade.connect(self._on_approval_decision)
        appr_bridge.paletteChanged.connect(lambda: _repaint_window_canvases(self._windows.get("approval")))
        self._bridges["approval"] = appr_bridge
        self._bridges["aidrawer"] = _make_aidrawer_bridge(
            ai_mod,
            ui_font=ui_font,
            mono_font=mono_font,
        )

        for overlay_key in OVERLAY_ORDER:
            _app_name, _mod_name, ctx_prop = APP_SPECS[overlay_key]
            qml_path = app_dirs[overlay_key] / "qml" / "Main.qml"
            ctx = QQmlContext(self._engine.rootContext(), self)
            ctx.setContextProperty(ctx_prop, self._bridges[overlay_key])
            comp = QQmlComponent(self._engine, QUrl.fromLocalFile(str(qml_path)), self)
            if comp.isError():
                errs = "; ".join(e.toString() for e in comp.errors())
                raise RuntimeError(f"Failed compiling QML for '{overlay_key}': {errs}")
            obj = comp.createWithInitialProperties({"visible": False}, ctx)
            if obj is None or comp.isError():
                errs = "; ".join(e.toString() for e in comp.errors())
                raise RuntimeError(f"Failed instantiating QML for '{overlay_key}': {errs}")
            if not isinstance(obj, QWindow):
                raise TypeError(f"Root object for '{overlay_key}' is {type(obj).__name__}, expected QWindow")
            obj.setVisible(False)
            flt = _HideOnCloseFilter(
                overlay_key,
                is_shutting_down=lambda: self._shutting_down,
                on_close=self._on_window_close_requested,
                parent=self,
            )
            obj.installEventFilter(flt)
            self._contexts[overlay_key] = ctx
            self._components[overlay_key] = comp
            self._windows[overlay_key] = obj
            self._filters[overlay_key] = flt

    def start_server(self) -> None:
        """Bind `QLocalServer` on the configured Unix socket path (or Windows named pipe)."""
        if os.name == "posix":
            sock_file = Path(self._socket_path)
            sock_file.parent.mkdir(parents=True, exist_ok=True)
            try:
                os.chmod(sock_file.parent, 0o700)
            except OSError:
                pass
            QLocalServer.removeServer(self._socket_path)
            sock_file.unlink(missing_ok=True)
            self._server.setSocketOptions(QLocalServer.SocketOption.UserAccessOption)
        else:
            QLocalServer.removeServer(self._socket_path)

        if not self._server.listen(self._socket_path):
            raise RuntimeError(
                f"QLocalServer failed listening on '{self._socket_path}': {self._server.errorString()}"
            )

        if os.name == "posix":
            try:
                os.chmod(self._socket_path, 0o600)
            except OSError:
                pass

    def shutdown(self) -> None:
        """Cleanly terminate pending requests, close pre-warmed windows, and remove socket."""
        if self._shutting_down:
            return
        self._shutting_down = True
        self._stop_fprint_verify()

        if self._active_approval is not None:
            self._finish_approval_entry(
                self._active_approval,
                {"approved": False, "method": "denied", "auth_method": "none", "password": "", "reason": "daemon_shutdown"},
            )
            self._active_approval = None
        while self._approval_queue:
            queued = self._approval_queue.popleft()
            self._finish_approval_entry(
                queued,
                {"approved": False, "method": "denied", "auth_method": "none", "password": "", "reason": "daemon_shutdown"},
            )

        for sock in list(self._client_buffers.keys()):
            try:
                sock.close()
            except Exception:
                pass
        self._client_buffers.clear()

        for win in list(self._windows.values()):
            try:
                win.hide()
                win.close()
                win.deleteLater()
            except Exception:
                pass
        self._windows.clear()
        QCoreApplication.sendPostedEvents(None, QEvent.Type.DeferredDelete)
        QCoreApplication.processEvents()

        for comp in list(self._components.values()):
            comp.deleteLater()
        self._components.clear()
        for ctx in list(self._contexts.values()):
            ctx.deleteLater()
        self._contexts.clear()
        QCoreApplication.sendPostedEvents(None, QEvent.Type.DeferredDelete)
        QCoreApplication.processEvents()
        self._engine.collectGarbage()
        self._bridges.clear()

        self._server.close()
        if os.name == "posix":
            Path(self._socket_path).unlink(missing_ok=True)

    # ── Window Presentation & Dismissal ─────────────────────────────────────

    def _position_window(self, name: str, win: QWindow) -> None:
        screen = QGuiApplication.primaryScreen()
        if screen is None:
            return
        geom = screen.availableGeometry()
        if geom.width() <= 0 or geom.height() <= 0:
            return
        w = max(1, win.width())
        h = max(1, win.height())
        if name == "approval":
            x = geom.x() + max(0, geom.width() - w - 12)
            y = geom.y() + 42
        elif name == "shotbar":
            x = geom.x() + max(0, (geom.width() - w) // 2)
            y = geom.y() + max(0, geom.height() - h - 48)
        else:
            x = geom.x() + max(0, (geom.width() - w) // 2)
            y = geom.y() + max(0, (geom.height() - h) // 2)
        win.setPosition(x, y)

    def _present_window(self, name: str) -> None:
        win = self._windows[name]
        self._position_window(name, win)
        win.show()
        win.raise_()
        win.requestActivate()
        self._last_shown = name

    def hide_overlay(self, name: str) -> None:
        win = self._windows.get(name)
        if win is None:
            return
        if name == "approval":
            _reset_window_text_inputs(win, focus_first=False)
            self._stop_fprint_verify()
        elif name == "aidrawer":
            ai_bridge = self._bridges.get("aidrawer")
            if ai_bridge is not None and hasattr(ai_bridge, "set_poll_active"):
                ai_bridge.set_poll_active(False)
        win.hide()

    def _on_window_close_requested(self, name: str) -> None:
        if name == "approval" and self._active_approval is not None:
            appr = self._bridges["approval"]
            assert isinstance(appr, ResidentApprovalBridge)
            appr.deny("window_closed")
            return
        self.hide_overlay(name)

    # ── Overlay Show Dispatchers ────────────────────────────────────────────

    def show_quicklook(self, file_path: str, theme: str | None = None, lang: str | None = None) -> None:
        bridge = self._bridges["quicklook"]
        bridge.configure(file_path=file_path, theme=theme, lang=lang)  # type: ignore[attr-defined]
        self._present_window("quicklook")

    def show_shotbar(self, image_path: str = "", theme: str | None = None, lang: str | None = None) -> None:
        bridge = self._bridges["shotbar"]
        bridge.configure(image_path=image_path, theme=theme, lang=lang)  # type: ignore[attr-defined]
        self._present_window("shotbar")

    def show_aidrawer(
        self,
        prompt: str = "",
        image: str = "",
        file: str = "",
        ocr: str = "",
        incident: str = "",
        theme: str | None = None,
        lang: str | None = None,
        reset: bool = False,
    ) -> None:
        bridge = self._bridges["aidrawer"]
        bridge.configure(  # type: ignore[attr-defined]
            prompt=prompt,
            image=image,
            file=file,
            ocr=ocr,
            incident=incident,
            theme=theme,
            lang=lang,
            reset=reset,
        )
        self._present_window("aidrawer")

    # ── Synchronous Approval Queue & Optional fprintd-verify ────────────────

    def _enqueue_approval(
        self,
        request: dict[str, Any],
        theme: str | None,
        lang: str | None,
        client: QLocalSocket,
    ) -> None:
        entry = _PendingApproval(request=request, theme=theme, lang=lang, client=client)
        self._approval_queue.append(entry)
        if self._active_approval is None:
            self._activate_next_approval()

    def _activate_next_approval(self) -> None:
        self._stop_fprint_verify()
        while self._approval_queue:
            entry = self._approval_queue.popleft()
            if entry.client.state() != QLocalSocket.LocalSocketState.ConnectedState:
                continue
            self._active_approval = entry
            appr = self._bridges["approval"]
            assert isinstance(appr, ResidentApprovalBridge)
            appr.configure(entry.request, theme=entry.theme, lang=entry.lang)

            win = self._windows["approval"]
            _reset_window_text_inputs(win, focus_first=appr.requireAuth)

            timeout_raw = entry.request.get("timeout_secs")
            if isinstance(timeout_raw, (int, float)) and timeout_raw > 0:
                timer = QTimer(self)
                timer.setSingleShot(True)
                timer.setInterval(int(timeout_raw * 1000))
                timer.timeout.connect(lambda e=entry: self._on_approval_timeout(e))
                timer.start()
                entry.timer = timer

            if os.name == "posix" and os.environ.get("QT_QPA_PLATFORM") != "offscreen" and shutil.which("nuka-sound"):
                try:
                    subprocess.Popen(
                        ["nuka-sound", "approval-prompt"],
                        stdout=subprocess.DEVNULL,
                        stderr=subprocess.DEVNULL,
                        start_new_session=True,
                    )
                except OSError:
                    pass

            self._present_window("approval")
            if appr.requireAuth:
                _reset_window_text_inputs(win, focus_first=True)
                if appr.has_real_fingerprint:
                    self._start_fprint_verify()
            return

        self._active_approval = None
        self.hide_overlay("approval")

    def _start_fprint_verify(self) -> None:
        self._stop_fprint_verify()
        if os.name != "posix" or os.environ.get("QT_QPA_PLATFORM") == "offscreen":
            return
        fprint_bin = shutil.which("fprintd-verify")
        if not fprint_bin:
            return
        proc = QProcess(self)
        proc.finished.connect(self._on_fprint_finished)
        proc.start(fprint_bin, [])
        self._fprint_proc = proc

    def _stop_fprint_verify(self) -> None:
        if self._fprint_proc is not None:
            proc = self._fprint_proc
            self._fprint_proc = None
            try:
                if proc.state() != QProcess.ProcessState.NotRunning:
                    proc.terminate()
                    if not proc.waitForFinished(150):
                        proc.kill()
            except Exception:
                pass
            proc.deleteLater()

    def _on_fprint_finished(self, exit_code: int, _exit_status: Any) -> None:
        proc = self._fprint_proc
        self._fprint_proc = None
        if proc is None:
            return
        out = bytes(proc.readAllStandardOutput()).decode("utf-8", errors="replace").lower()
        proc.deleteLater()
        if exit_code == 0 and "verify-match" in out and self._active_approval is not None:
            appr = self._bridges["approval"]
            assert isinstance(appr, ResidentApprovalBridge)
            appr.approveFingerprint()

    def _on_approval_timeout(self, entry: _PendingApproval) -> None:
        if self._active_approval is entry:
            appr = self._bridges["approval"]
            assert isinstance(appr, ResidentApprovalBridge)
            appr.deny("timed_out")

    def _on_approval_decision(self, _approved: bool, _reason: str) -> None:
        self._stop_fprint_verify()
        entry = self._active_approval
        self._active_approval = None

        appr = self._bridges["approval"]
        assert isinstance(appr, ResidentApprovalBridge)
        payload = appr.decision_payload()

        win = self._windows["approval"]
        _reset_window_text_inputs(win, focus_first=False)
        win.hide()

        if entry is not None:
            self._finish_approval_entry(entry, payload)

        if self._approval_queue:
            QTimer.singleShot(0, self._activate_next_approval)

    def _finish_approval_entry(self, entry: _PendingApproval, payload: dict[str, Any]) -> None:
        if entry.timer is not None:
            entry.timer.stop()
            entry.timer.deleteLater()
            entry.timer = None
        self._send_reply(entry.client, payload)

    # ── QLocalServer Client Handling ────────────────────────────────────────

    def _on_new_connection(self) -> None:
        while self._server.hasPendingConnections():
            sock = self._server.nextPendingConnection()
            if sock is None:
                continue
            self._client_buffers[sock] = bytearray()
            sock.readyRead.connect(lambda s=sock: self._on_client_ready_read(s))
            sock.disconnected.connect(lambda s=sock: self._on_client_disconnected(s))

    def _on_client_ready_read(self, sock: QLocalSocket) -> None:
        buf = self._client_buffers.get(sock)
        if buf is None:
            return
        buf.extend(bytes(sock.readAll()))
        if len(buf) > 1024 * 1024:
            self._client_buffers.pop(sock, None)
            self._send_reply(sock, {"ok": False, "error": "request_too_large"})
            return
        if b"\n" not in buf:
            return
        raw_line = bytes(buf.split(b"\n", 1)[0]).decode("utf-8", errors="replace").strip()
        self._client_buffers.pop(sock, None)
        if not raw_line:
            self._send_reply(sock, {"ok": False, "error": "empty_request"})
            return
        try:
            msg = json.loads(raw_line)
        except json.JSONDecodeError as exc:
            self._send_reply(sock, {"ok": False, "error": f"invalid_json: {exc}"})
            return
        if not isinstance(msg, dict):
            self._send_reply(sock, {"ok": False, "error": "request_must_be_object"})
            return
        self._dispatch_message(sock, msg)

    def _on_client_disconnected(self, sock: QLocalSocket) -> None:
        self._client_buffers.pop(sock, None)
        if self._active_approval is not None and self._active_approval.client is sock:
            entry = self._active_approval
            self._active_approval = None
            if entry.timer is not None:
                entry.timer.stop()
                entry.timer.deleteLater()
                entry.timer = None
            self.hide_overlay("approval")
            if self._approval_queue:
                QTimer.singleShot(0, self._activate_next_approval)
        else:
            self._approval_queue = deque(e for e in self._approval_queue if e.client is not sock)
        sock.deleteLater()

    def _send_reply(self, sock: QLocalSocket, payload: dict[str, Any]) -> None:
        if sock.state() != QLocalSocket.LocalSocketState.ConnectedState:
            return
        try:
            raw = (json.dumps(payload, ensure_ascii=False) + "\n").encode("utf-8")
            sock.write(raw)
            sock.flush()
            if sock.bytesToWrite() > 0:
                sock.waitForBytesWritten(200)
            sock.disconnectFromServer()
        except Exception:
            pass

    def _dispatch_message(self, sock: QLocalSocket, msg: dict[str, Any]) -> None:
        overlay = str(msg.get("overlay") or "").strip().lower()
        theme = msg.get("theme")
        lang = msg.get("lang")

        try:
            if overlay == "ping":
                self._send_reply(sock, {"ok": True, "prewarmed": self.prewarmed_names})
                return

            if overlay == "quicklook":
                file_path = str(msg.get("file") or "")
                self.show_quicklook(file_path=file_path, theme=theme, lang=lang)
                self._send_reply(sock, {"ok": True})
                return

            if overlay == "shotbar":
                image_path = str(msg.get("image") or "")
                self.show_shotbar(image_path=image_path, theme=theme, lang=lang)
                self._send_reply(sock, {"ok": True})
                return

            if overlay == "aidrawer":
                self.show_aidrawer(
                    prompt=str(msg.get("prompt") or ""),
                    image=str(msg.get("image") or ""),
                    file=str(msg.get("file") or ""),
                    ocr=str(msg.get("ocr") or ""),
                    incident=str(msg.get("incident") or ""),
                    theme=theme,
                    lang=lang,
                    reset=bool(msg.get("reset", False)),
                )
                self._send_reply(sock, {"ok": True})
                return

            if overlay == "approval":
                req = msg.get("request")
                req_dict = req if isinstance(req, dict) else {}
                # Hold `sock` open until the user clicks Allow/Deny or authenticates.
                self._enqueue_approval(req_dict, theme=theme, lang=lang, client=sock)
                return

            if overlay == "hide":
                target = str(msg.get("target") or "all").strip().lower()
                if target == "all":
                    for name in OVERLAY_ORDER:
                        self.hide_overlay(name)
                elif target in self._windows:
                    self.hide_overlay(target)
                self._send_reply(sock, {"ok": True})
                return

            self._send_reply(sock, {"ok": False, "error": f"unknown_overlay: {overlay}"})
        except Exception as exc:
            self._send_reply(sock, {"ok": False, "error": str(exc)})


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="NukaOS v2.1 Resident Zero-Latency Overlay Daemon")
    parser.add_argument("--socket", default=None, help="Override UDS socket path (or pipe name on Windows)")
    parser.add_argument("--no-watch", action="store_true", help="Disable ~/.config/nuka filesystem watcher")
    args, qt_args = parser.parse_known_args(argv)

    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")
    app = QGuiApplication([sys.argv[0], *qt_args])
    app.setApplicationName("nuka-overlayd")
    app.setDesktopFileName("nuka-overlayd")
    app.setOrganizationName("NukaOS")
    app.setQuitOnLastWindowClosed(False)

    sock_path = args.socket or default_socket_path()
    daemon = OverlayDaemon(socket_path=sock_path, watch_config=not args.no_watch)
    daemon.prewarm_all()
    daemon.start_server()

    def _handle_sig(_signum: int, _frame: Any) -> None:
        daemon.shutdown()
        app.quit()

    for sig_name in ("SIGINT", "SIGTERM"):
        sig = getattr(signal, sig_name, None)
        if sig is not None:
            try:
                signal.signal(sig, _handle_sig)
            except (OSError, ValueError):
                pass

    # Periodic wake so Python signal handlers fire promptly inside Qt's event loop.
    sig_pulse = QTimer()
    sig_pulse.setInterval(250)
    sig_pulse.timeout.connect(lambda: None)
    sig_pulse.start()

    try:
        return app.exec()
    finally:
        daemon.shutdown()


if __name__ == "__main__":
    raise SystemExit(main())
