#!/usr/bin/env python3
"""NukaOS Native Software, Updates & Firmware Center (`nuka-store-gui`).

Strictly follows AGENTS.md architectural visual contract:
  - 34px matte titlebar + 192px left sidebar with 1.75px flat SVG icons
  - 1:1 Obsidian Dark <-> Alabaster Light polarity symmetry
  - High-contrast Ivory/Ink primary CTAs, restrained Champagne Gold <= 5%
  - ZERO redundant explanatory gray subtitles (high-entropy telemetry only)
"""

from __future__ import annotations

import argparse
import atexit
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
from typing import Any

from PySide6.QtCore import Property, QObject, QUrl, Signal, Slot
from PySide6.QtGui import QFont, QFontDatabase, QGuiApplication
from PySide6.QtQml import QQmlApplicationEngine

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parent.parent
NUKA_CONFIG_DIR = Path.home() / ".config" / "nuka"

DARK_PALETTE: dict[str, str] = {
    "bgWindow": "#0C0C11",
    "bgTitlebar": "#0F0F15",
    "bgSidebar": "#101016",
    "bgSurface": "#15151D",
    "bgSurfaceAlt": "#191923",
    "bgHover": "#1D1D28",
    "bgSelected": "#1C1C26",
    "bgInput": "#111118",
    "bgPill": "#1C1C27",
    "border": "#242430",
    "borderStrong": "#343446",
    "divider": "#1F1F2B",
    "textPrimary": "#F0F0F4",
    "textSecondary": "#A0A0B0",
    "textMuted": "#727284",
    "accentGold": "#D4AF37",
    "primaryBtnBg": "#EAEAF0",
    "primaryBtnHover": "#FFFFFF",
    "primaryBtnFg": "#101016",
    "sage": "#46AE6B",
    "sageBg": "#13241A",
    "sageBorder": "#265336",
    "blue": "#5B8DEF",
    "blueBg": "#141F33",
    "blueBorder": "#294473",
    "amber": "#D98245",
    "amberBg": "#271B12",
    "amberBorder": "#593A22",
    "crimson": "#D95B5B",
    "crimsonBg": "#281416",
}

LIGHT_PALETTE: dict[str, str] = {
    "bgWindow": "#F7F6F3",
    "bgTitlebar": "#F1F0EC",
    "bgSidebar": "#F2F1ED",
    "bgSurface": "#FFFFFF",
    "bgSurfaceAlt": "#F4F3EF",
    "bgHover": "#EAE8E1",
    "bgSelected": "#FFFFFF",
    "bgInput": "#FFFFFF",
    "bgPill": "#EEEDE8",
    "border": "#DCD9D0",
    "borderStrong": "#C6C2B7",
    "divider": "#E4E1D9",
    "textPrimary": "#15151C",
    "textSecondary": "#484858",
    "textMuted": "#6C6C7C",
    "accentGold": "#9C7614",
    "primaryBtnBg": "#18181F",
    "primaryBtnHover": "#2B2B36",
    "primaryBtnFg": "#FFFFFF",
    "sage": "#2E8550",
    "sageBg": "#E6F4EC",
    "sageBorder": "#A6D4B8",
    "blue": "#3B6BC4",
    "blueBg": "#E7EFFB",
    "blueBorder": "#AFC6EE",
    "amber": "#B86327",
    "amberBg": "#FBF0E6",
    "amberBorder": "#E5C0A2",
    "crimson": "#B54545",
    "crimsonBg": "#FBEAEA",
}

CURATED_CATALOG: list[dict[str, Any]] = [
    {
        "id": "dev.zed.Zed",
        "pkg": "zed",
        "name": "Zed Editor",
        "version": "0.172.0",
        "source": "Flathub",
        "category": "development",
        "size": "142 MB",
        "icon": "dev",
    },
    {
        "id": "org.mozilla.firefox",
        "pkg": "firefox",
        "name": "Firefox",
        "version": "134.0",
        "source": "Arch",
        "category": "discover",
        "size": "248 MB",
        "icon": "app-browser",
    },
    {
        "id": "com.obsproject.Studio",
        "pkg": "obs-studio",
        "name": "OBS Studio",
        "version": "31.0.1",
        "source": "Flathub",
        "category": "media",
        "size": "218 MB",
        "icon": "app-record",
    },
    {
        "id": "io.podman_desktop.PodmanDesktop",
        "pkg": "distrobox",
        "name": "Distrobox",
        "version": "1.8.1",
        "source": "Arch",
        "category": "containers",
        "size": "186 MB",
        "icon": "containers",
    },
    {
        "id": "org.blender.Blender",
        "pkg": "blender",
        "name": "Blender",
        "version": "4.3.2",
        "source": "Arch",
        "category": "media",
        "size": "348 MB",
        "icon": "media",
    },
    {
        "id": "org.libreoffice.LibreOffice",
        "pkg": "libreoffice-fresh",
        "name": "LibreOffice",
        "version": "25.2.0",
        "source": "Flathub",
        "category": "office",
        "size": "312 MB",
        "icon": "office",
    },
    {
        "id": "org.inkscape.Inkscape",
        "pkg": "inkscape",
        "name": "Inkscape",
        "version": "1.4.0",
        "source": "Flathub",
        "category": "media",
        "size": "112 MB",
        "icon": "app-pen",
    },
    {
        "id": "com.tencent.WeChat",
        "pkg": "com.tencent.WeChat",
        "name": "WeChat",
        "version": "4.0.1",
        "source": "Flathub",
        "category": "office",
        "size": "164 MB",
        "icon": "app-chat",
    },
]


def _detect_is_dark(override: str | None = None) -> bool:
    if override in ("dark", "light"):
        return override == "dark"
    gpui = NUKA_CONFIG_DIR / "gpui-theme.json"
    if gpui.is_file():
        try:
            d = json.loads(gpui.read_text(encoding="utf-8"))
            if "is_dark" in d:
                return bool(d["is_dark"])
        except Exception:  # noqa: BLE001
            pass
    return True


def _detect_is_zh(override: str | None = None) -> bool:
    if override:
        return override.lower().startswith("zh")
    loc = NUKA_CONFIG_DIR / "locale.json"
    if loc.is_file():
        try:
            d = json.loads(loc.read_text(encoding="utf-8"))
            return str(d.get("lang") or "").lower().startswith("zh")
        except Exception:  # noqa: BLE001
            pass
    return (os.environ.get("LANG") or "").lower().startswith("zh")


def _resolve_fonts() -> tuple[str, str]:
    if os.name == "nt":
        win_fonts = Path(os.environ.get("WINDIR", r"C:\Windows")) / "Fonts"
        for ttf in ("segoeui.ttf", "segoeuib.ttf", "consola.ttf", "msyh.ttc"):
            p = win_fonts / ttf
            if p.exists():
                QFontDatabase.addApplicationFont(str(p))
        avail = set(QFontDatabase.families())
        ui = next((f for f in ("Inter", "Segoe UI", "Microsoft YaHei UI", "Arial") if f in avail), "Arial")
        mono = next((f for f in ("JetBrains Mono", "Consolas", "Courier New") if f in avail), ui)
        cjk = [f for f in ("Microsoft YaHei UI", "Microsoft YaHei", "SimHei") if f in avail]
        if cjk:
            QFont.insertSubstitutions(ui, cjk)
            QFont.insertSubstitutions(mono, cjk)
        return ui, mono
    return "Inter", "JetBrains Mono"


def _parse_update_row(line: str) -> dict[str, str]:
    m = re.match(r"^\s*(\S+)\s+(\S+)\s*->\s*(\S+)\s*$", line)
    if m:
        name, old_v, new_v = m.group(1), m.group(2), m.group(3)
    else:
        parts = line.split()
        name = parts[0] if parts else line
        old_v = parts[1] if len(parts) > 1 else ""
        new_v = parts[-1] if len(parts) > 2 else ""
    source = "nuka" if name.startswith("nuka-") else "arch"
    return {"name": name, "current": old_v, "target": new_v, "source": source}


class StoreBridge(QObject):
    changed = Signal()
    toastChanged = Signal()

    def __init__(
        self,
        theme_override: str | None = None,
        lang_override: str | None = None,
        preview_mode: bool = False,
        parent: QObject | None = None,
    ) -> None:
        super().__init__(parent)
        self._preview_mode = preview_mode or (os.name != "posix")
        self._is_dark = _detect_is_dark(theme_override)
        self._is_zh = _detect_is_zh(lang_override)
        self._ui_font, self._mono_font = _resolve_fonts()
        self._active_tab = "apps"  # apps | updates | firmware
        self._category = "discover"
        self._search = ""
        self._toast = ""
        self._icon_tmp: Path | None = None
        self._icon_cache: dict[tuple[str, bool, bool], str] = {}
        atexit.register(self._cleanup)

        self._apps: list[dict[str, Any]] = []
        self._updates_info: dict[str, Any] = {}
        self._update_rows: list[dict[str, str]] = []
        self._firmware_devices: list[dict[str, Any]] = []
        self._firmware_updates: list[dict[str, Any]] = []
        self._flathub_ready = False

        self.refreshAll()

    def _cleanup(self) -> None:
        if self._icon_tmp and self._icon_tmp.exists():
            shutil.rmtree(self._icon_tmp, ignore_errors=True)
            self._icon_tmp = None

    def _p(self) -> dict[str, str]:
        return DARK_PALETTE if self._is_dark else LIGHT_PALETTE

    @Property(bool, notify=changed)
    def isDark(self) -> bool:
        return self._is_dark

    @Property(bool, notify=changed)
    def isZh(self) -> bool:
        return self._is_zh

    @Property(str, constant=True)
    def uiFont(self) -> str:
        return self._ui_font

    @Property(str, constant=True)
    def monoFont(self) -> str:
        return self._mono_font

    @Property("QVariantMap", notify=changed)
    def pal(self) -> dict[str, str]:
        return self._p()

    @Property(str, notify=changed)
    def activeTab(self) -> str:
        return self._active_tab

    @Slot(str)
    def setActiveTab(self, tab: str) -> None:
        if tab in ("apps", "updates", "firmware") and tab != self._active_tab:
            self._active_tab = tab
            self.changed.emit()

    @Property(str, notify=changed)
    def category(self) -> str:
        return self._category

    @Slot(str)
    def setCategory(self, cat: str) -> None:
        self._active_tab = "apps"
        if cat != self._category:
            self._category = cat
        self.changed.emit()

    @Slot()
    def toggleTheme(self) -> None:
        self._is_dark = not self._is_dark
        self.changed.emit()

    @Property(str, notify=changed)
    def searchQuery(self) -> str:
        return self._search

    @Slot(str)
    def setSearchQuery(self, q: str) -> None:
        if q != self._search:
            self._search = q
            self.changed.emit()

    @Property(str, notify=toastChanged)
    def toast(self) -> str:
        return self._toast

    def _notify(self, msg: str) -> None:
        self._toast = msg
        self.toastChanged.emit()

    @Slot(str, bool, result=str)
    @Slot(str, bool, bool, result=str)
    def iconUrl(self, name: str, active: bool = False, _dark_flag: bool = True) -> str:
        key = (name, bool(active), self._is_dark)
        cached = self._icon_cache.get(key)
        if cached:
            return cached
        src = SCRIPT_DIR / "icons" / f"{name}.svg"
        if not src.is_file():
            return ""
        if self._is_dark:
            stroke = "#F2F2F6" if active else "#9696A8"
        else:
            stroke = "#14141C" if active else "#5E5E70"
        if self._icon_tmp is None:
            self._icon_tmp = Path(tempfile.mkdtemp(prefix="nuka-store-icons-"))
        out = self._icon_tmp / f"{name}_{'d' if self._is_dark else 'l'}_{'a' if active else 'i'}.svg"
        raw = src.read_text(encoding="utf-8")
        recolored = raw.replace("#C8C8D4", stroke)
        out.write_text(recolored, encoding="utf-8", newline="\n")
        url = QUrl.fromLocalFile(str(out)).toString()
        self._icon_cache[key] = url
        return url

    @Property("QVariantList", notify=changed)
    def filteredApps(self) -> list[dict[str, Any]]:
        q = self._search.strip().lower()
        out = []
        for app in self._apps:
            if self._category == "installed" and not app.get("installed"):
                continue
            if self._category not in ("discover", "installed") and app.get("category") != self._category:
                continue
            if q and q not in f"{app['name']} {app['id']} {app['source']}".lower():
                continue
            out.append(app)
        return out

    @Property("QVariantMap", notify=changed)
    def categoryCounts(self) -> dict[str, int]:
        return {
            "discover": len(self._apps),
            "installed": sum(1 for a in self._apps if a.get("installed")),
            "development": sum(1 for a in self._apps if a.get("category") == "development"),
            "media": sum(1 for a in self._apps if a.get("category") == "media"),
            "office": sum(1 for a in self._apps if a.get("category") == "office"),
            "containers": sum(1 for a in self._apps if a.get("category") == "containers"),
        }

    @Property("QVariantMap", notify=changed)
    def updatesInfo(self) -> dict[str, Any]:
        return self._updates_info

    @Property("QVariantList", notify=changed)
    def updateRows(self) -> list[dict[str, str]]:
        q = self._search.strip().lower()
        if not q:
            return self._update_rows
        return [r for r in self._update_rows if q in r["name"].lower() or q in r["source"].lower()]

    @Property(int, notify=changed)
    def pendingUpdateCount(self) -> int:
        return len(self._update_rows)

    @Property("QVariantList", notify=changed)
    def firmwareDevices(self) -> list[dict[str, Any]]:
        return self._firmware_devices

    @Property(int, notify=changed)
    def firmwareUpdateCount(self) -> int:
        return len(self._firmware_updates)

    @Property(bool, notify=changed)
    def flathubReady(self) -> bool:
        return self._flathub_ready

    @Slot()
    def refreshAll(self) -> None:
        self._load_apps()
        self._load_updates()
        self._load_firmware()
        self.changed.emit()

    def _load_apps(self) -> None:
        installed_pacman: set[str] = set()
        installed_flatpak: set[str] = set()
        if not self._preview_mode:
            if shutil.which("pacman"):
                r = subprocess.run(["pacman", "-Qq"], capture_output=True, text=True, timeout=4, check=False)
                if r.returncode == 0:
                    installed_pacman = {ln.strip() for ln in r.stdout.splitlines() if ln.strip()}
            if shutil.which("flatpak"):
                rem = subprocess.run(["flatpak", "remotes", "--columns=name"], capture_output=True, text=True, timeout=3, check=False)
                self._flathub_ready = "flathub" in rem.stdout.lower()
                fl = subprocess.run(["flatpak", "list", "--app", "--columns=application"], capture_output=True, text=True, timeout=4, check=False)
                if fl.returncode == 0:
                    installed_flatpak = {ln.strip() for ln in fl.stdout.splitlines() if ln.strip()}
        else:
            self._flathub_ready = True
            installed_pacman = {"firefox", "distrobox"}
            installed_flatpak = {"dev.zed.Zed"}

        apps: list[dict[str, Any]] = []
        for entry in CURATED_CATALOG:
            item = dict(entry)
            if item["source"] == "Flathub":
                item["installed"] = item["id"] in installed_flatpak
            else:
                item["installed"] = item["pkg"] in installed_pacman
            apps.append(item)
        self._apps = apps

    def _load_updates(self) -> None:
        if not self._preview_mode and shutil.which("nuka-update"):
            r = subprocess.run(["nuka-update", "check", "--json"], capture_output=True, text=True, timeout=15, check=False)
            if r.returncode == 0 and r.stdout.strip():
                try:
                    info = json.loads(r.stdout)
                    self._updates_info = info
                    self._update_rows = [_parse_update_row(p) for p in (info.get("packages") or [])]
                    return
                except json.JSONDecodeError:
                    pass
        if self._preview_mode:
            pkgs = [
                "nuka-shell 0.2.0.r47 -> 0.2.0.r48",
                "nuka-cli-suite 0.2.0.r47 -> 0.2.0.r48",
                "nuka-gui-suite 0.2.0.r47 -> 0.2.0.r48",
                "mesa 25.0.1-1 -> 25.0.2-1",
                "pipewire 1.4.0-1 -> 1.4.1-1",
                "flatpak 1.16.0-1 -> 1.16.1-1",
                "fwupd 2.0.6-1 -> 2.0.7-1",
            ]
            self._updates_info = {"version": "0.2.0", "pending_count": len(pkgs), "packages": pkgs}
            self._update_rows = [_parse_update_row(p) for p in pkgs]
        else:
            self._updates_info = {"version": "0.2.0", "pending_count": 0, "packages": []}
            self._update_rows = []

    def _load_firmware(self) -> None:
        self._firmware_devices = []
        self._firmware_updates = []
        if not self._preview_mode and shutil.which("fwupdmgr"):
            r = subprocess.run(["fwupdmgr", "get-devices", "--json"], capture_output=True, text=True, timeout=8, check=False)
            if r.returncode == 0 and r.stdout.strip():
                try:
                    data = json.loads(r.stdout)
                    for dev in data.get("Devices") or []:
                        name = str(dev.get("Name") or "")
                        if not name:
                            continue
                        releases = dev.get("Releases") or []
                        has_upd = any(bool(rel.get("Flags")) for rel in releases)
                        entry = {
                            "id": str(dev.get("DeviceId") or name),
                            "name": name,
                            "vendor": str(dev.get("Vendor") or ""),
                            "version": str(dev.get("Version") or "—"),
                            "has_update": has_upd,
                        }
                        self._firmware_devices.append(entry)
                        if has_upd:
                            self._firmware_updates.append(entry)
                except json.JSONDecodeError:
                    pass
            return

        if self._preview_mode:
            self._firmware_devices = [
                {"id": "fw-bios", "name": "UEFI System Firmware", "vendor": "LVFS", "version": "1.24.0 → 1.25.0", "has_update": True},
                {"id": "fw-nvme", "name": "Samsung PM9A1 NVMe", "vendor": "Samsung", "version": "GXA7601Q → GXA7801Q", "has_update": True},
                {"id": "fw-tb", "name": "Thunderbolt 4 Host Router", "vendor": "Intel", "version": "41.02", "has_update": False},
            ]
            self._firmware_updates = [d for d in self._firmware_devices if d["has_update"]]

    @Slot(str, str, bool)
    def toggleAppInstall(self, app_id: str, source: str, currently_installed: bool) -> None:
        target = next((a for a in self._apps if a["id"] == app_id), None)
        if not target:
            return
        if self._preview_mode:
            target["installed"] = not currently_installed
            self.changed.emit()
            self._notify(f"{target['name']} · {'Removed' if currently_installed else 'Installed'}")
            return

        if source == "Flathub" and shutil.which("flatpak"):
            action = "uninstall" if currently_installed else "install"
            cmd = ["flatpak", action, "-y", app_id] if currently_installed else ["flatpak", "install", "-y", "flathub", app_id]
            proc = subprocess.run(cmd, capture_output=True, text=True, check=False)
            if proc.returncode == 0:
                self._notify(f"{target['name']} {action}ed")
                self.refreshAll()
            else:
                self._notify((proc.stderr or "flatpak failed").strip()[:90])
        else:
            pkg = str(target.get("pkg") or app_id)
            method = "PkgRemove" if currently_installed else "PkgInstall"
            self._call_guard_dbus(method, [pkg])

    def _call_guard_dbus(self, method: str, pkgs: list[str] | None = None) -> None:
        if self._preview_mode:
            self._notify(f"{method} queued")
            return
        if shutil.which("busctl"):
            if method == "SystemUpdate":
                args = ["busctl", "call", "org.nukaos.Guard1", "/org/nukaos/Guard1", "org.nukaos.Guard1", "SystemUpdate", "b", "false"]
            else:
                p_list = pkgs or []
                args = [
                    "busctl", "call", "org.nukaos.Guard1", "/org/nukaos/Guard1", "org.nukaos.Guard1",
                    method, "asb", str(len(p_list)), *p_list, "false",
                ]
            r = subprocess.run(args, capture_output=True, text=True, check=False)
            if r.returncode == 0:
                self._notify("Transaction completed")
                self.refreshAll()
            else:
                self._notify((r.stderr or r.stdout or "Guard D-Bus failed").strip()[:100])
        elif shutil.which("nuka-guardd"):
            cmd = ["pkexec", "nuka-guardd", "system-update"] if method == "SystemUpdate" else ["pkexec", "nuka-guardd", "pkg-install", *(pkgs or [])]
            subprocess.Popen(cmd)  # noqa: S603
            self._notify(f"Started {method}")

    @Slot()
    def applySystemUpdates(self) -> None:
        if self._preview_mode:
            self._update_rows = []
            self._updates_info["pending_count"] = 0
            self.changed.emit()
            self._notify("System updated")
            return
        self._call_guard_dbus("SystemUpdate")

    @Slot()
    def applyFirmwareUpdates(self) -> None:
        if self._preview_mode:
            for d in self._firmware_devices:
                d["has_update"] = False
            self._firmware_updates = []
            self.changed.emit()
            self._notify("Firmware staged")
            return
        if shutil.which("fwupdmgr"):
            r = subprocess.run(["pkexec", "fwupdmgr", "update", "-y"], capture_output=True, text=True, check=False)
            self._notify("Firmware updated" if r.returncode == 0 else (r.stderr or "fwupdmgr error")[:90])
            self.refreshAll()


def main() -> int:
    parser = argparse.ArgumentParser(description="NukaOS Software & Update Center")
    parser.add_argument("--tab", choices=["apps", "updates", "firmware"], default="apps")
    parser.add_argument("--theme", choices=["dark", "light"], default=None)
    parser.add_argument("--lang", default=None)
    parser.add_argument("--preview", action="store_true")
    args, qt_args = parser.parse_known_args()

    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")
    app = QGuiApplication([sys.argv[0], *qt_args])
    app.setApplicationName("nuka-store")
    app.setDesktopFileName("nuka-store")
    app.setOrganizationName("NukaOS")

    bridge = StoreBridge(theme_override=args.theme, lang_override=args.lang, preview_mode=args.preview)
    bridge.setActiveTab(args.tab)
    app.setFont(QFont(bridge.uiFont, 10))

    engine = QQmlApplicationEngine()
    engine.rootContext().setContextProperty("store", bridge)
    engine.load(QUrl.fromLocalFile(str(SCRIPT_DIR / "qml" / "Main.qml")))
    if not engine.rootObjects():
        return 1
    return app.exec()


if __name__ == "__main__":
    sys.exit(main())
