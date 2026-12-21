#!/usr/bin/env python3
"""NukaOS Arke-modeled Native File Manager (Qt6 QML + PySide6).

Provides matte-Obsidian + champagne-gold workstation file browsing backed by real
filesystem I/O and the NukaOS Rust `nuka-files` / `nuka-indexd` CLI binaries when
present, with instant fuzzy search, multi-tab workspace, dual-pane split view,
live code/text preview, and Btrfs copy-on-write reflink smart copy.
"""

from __future__ import annotations

import argparse
import atexit
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass, field
from datetime import datetime
import fnmatch
import hashlib
import html
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile
import threading
import time
import urllib.parse
import zipfile

from PySide6.QtCore import (
    Property,
    QFileSystemWatcher,
    QObject,
    Qt,
    QTimer,
    QUrl,
    Signal,
    Slot,
)
from PySide6.QtGui import QFont, QFontDatabase, QGuiApplication, QImageReader
from PySide6.QtQml import QQmlApplicationEngine

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parent.parent
ICONS_DIR = SCRIPT_DIR / "icons"
NUKA_CONFIG_DIR = Path.home() / ".config" / "nuka"

DARK_PALETTE: dict[str, str] = {
    "bgWindow": "#0E0E13",
    "bgToolbar": "#13131A",
    "bgSidebar": "#111116",
    "bgList": "#0E0E13",
    "bgSurface": "#171720",
    "bgSurfaceHover": "#1E1E28",
    "bgInput": "#171720",
    "bgCode": "#0B0B10",
    "bgStatusBar": "#0B0B0F",
    "bgSelected": "#221D13",
    "bgSelectedInactive": "#181822",
    "border": "#24242E",
    "borderHover": "#323242",
    "divider": "#24242E",
    "subDivider": "#1F1F28",
    "gold": "#D4AF37",
    "goldBright": "#E6C765",
    "goldText": "#E4C562",
    "goldFg": "#0E0E13",
    "goldTintBg": "#241F13",
    "goldTintHover": "#2A2417",
    "goldTintBorder": "#4A3E1E",
    "selectionBg": "#4A3E1D",
    "selectionFg": "#F7E5A8",
    "textPrimary": "#ECECF1",
    "textBody": "#DCDCE4",
    "textSecondary": "#9B9BA8",
    "textMuted": "#6E6E7C",
    "textSelectedMeta": "#B8AC8B",
    "statusOk": "#7FB88A",
    "statusOkBg": "#111E17",
    "statusOkBorder": "#244230",
    "statusWarn": "#E5B54F",
    "statusDanger": "#D96B6B",
    "statusDangerBg": "#1C1214",
    "statusDangerBorder": "#4A2429",
    "scrollbarThumb": "#2B2B38",
    "trackBg": "#23232F",
    "segmentActive": "#23232F",
    "segmentHover": "#1D1D27",
    "tabActive": "#1E1E27",
    "tabHover": "#171720",
    "searchBannerBg": "#161410",
    "searchBannerBorder": "#292316",
    "activePaneBorder": "#2D291C",
    "inactivePaneHeader": "#101016",
    "sageAccent": "#4FB585",
    "dropTargetBg": "#122019",
    "gitModified": "#D9A044",
    "gitAdded": "#4FB585",
}

LIGHT_PALETTE: dict[str, str] = {
    "bgWindow": "#FAFAFC",
    "bgToolbar": "#F3F3F7",
    "bgSidebar": "#F2F2F6",
    "bgList": "#FAFAFC",
    "bgSurface": "#FFFFFF",
    "bgSurfaceHover": "#E8E8F1",
    "bgInput": "#FFFFFF",
    "bgCode": "#FFFFFF",
    "bgStatusBar": "#EFEFF4",
    "bgSelected": "#F4EFE1",
    "bgSelectedInactive": "#ECECF4",
    "border": "#D6D6E2",
    "borderHover": "#B5B5C6",
    "divider": "#DDDDE7",
    "subDivider": "#E8E8F0",
    "gold": "#9C7614",
    "goldBright": "#B38B1D",
    "goldText": "#8A6510",
    "goldFg": "#FFFFFF",
    "goldTintBg": "#F5EFE0",
    "goldTintHover": "#ECE2C7",
    "goldTintBorder": "#D6C082",
    "selectionBg": "#E9D9A4",
    "selectionFg": "#121216",
    "textPrimary": "#121216",
    "textBody": "#24242E",
    "textSecondary": "#4A4A5A",
    "textMuted": "#666678",
    "textSelectedMeta": "#6B5419",
    "statusOk": "#256336",
    "statusOkBg": "#E7F4EC",
    "statusOkBorder": "#A9D5B7",
    "statusWarn": "#8A5E10",
    "statusDanger": "#A83333",
    "statusDangerBg": "#FCECEC",
    "statusDangerBorder": "#E5B2B5",
    "scrollbarThumb": "#C8C8D6",
    "trackBg": "#DCDCE6",
    "segmentActive": "#FFFFFF",
    "segmentHover": "#ECECF4",
    "tabActive": "#F4EFE1",
    "tabHover": "#EAEAF2",
    "searchBannerBg": "#FBF6E8",
    "searchBannerBorder": "#E2D09E",
    "activePaneBorder": "#D6C082",
    "inactivePaneHeader": "#F0F0F5",
    "sageAccent": "#2C8258",
    "dropTargetBg": "#E7F4ED",
    "gitModified": "#B87D1B",
    "gitAdded": "#2E8B5F",
}

TRANSLATIONS: dict[str, dict[str, str]] = {
    "en": {
        "app_title": "Files",
        "search_placeholder": "Search files...",
        "list": "List",
        "dual": "Dual",
        "preview": "Inspector",
        "pinned": "PLACES",
        "favorites": "FAVORITES",
        "favorites_empty": "Right-click a folder to pin",
        "favorite_add": "Add to Favorites",
        "favorite_remove": "Remove Favorite",
        "favorite_short": "Favorite",
        "favorited_short": "Favorited",
        "favorited_notice": "Added to Favorites",
        "unfavorited_notice": "Removed from Favorites",
        "open_tabs": "OPEN TABS",
        "drives": "DRIVES",
        "drives_mounts": "DRIVES & MOUNTS",
        "bm_home": "Home",
        "bm_desktop": "Desktop",
        "bm_documents": "Documents",
        "bm_downloads": "Downloads",
        "bm_root": "Root /",
        "bm_trash": "Trash",
        "col_name": "Name",
        "col_kind": "Kind",
        "col_size": "Size",
        "col_modified": "Modified",
        "clear": "Clear",
        "filtered": "Filtered",
        "matches": "matches",
        "item": "item",
        "items": "items",
        "folder": "Folder",
        "file": "File",
        "dir_short": "Dir",
        "no_matches": "No matching files",
        "empty_folder": "This folder is empty",
        "no_selection": "No selection",
        "reflink_copy": "Reflink Copy",
        "copy_path": "Copy Path",
        "lines": "lines",
        "binary_file": "Binary file",
        "info": "INFO",
        "modified": "Modified",
        "location": "Location",
        "backend_ready": "Btrfs Reflink ready · nuka-indexd",
        "selected": "selected",
        "copied_path": "Copied path",
        "select_file_copy": "Select a file to copy",
        "reflink_files_only": "Smart reflink copy applies to files",
        "copied": "Copied",
        "copy_failed": "Copy failed",
        "archive_readonly": "Archive · Read-only",
        "archive_entries": "entries",
        "extract_here": "Extract Here",
        "extract_to_folder": "Extract to Folder",
        "browse_archive": "Browse Archive",
        "close_archive": "Exit",
        "compress_zip": "Compress to .zip",
        "compress_tar_zst": "Compress to .tar.zst",
        "open_item": "Open",
        "open_new_tab": "Open in New Tab",
        "quick_look": "Quick Look",
        "move_to_trash": "Move to Trash",
        "eject": "Eject",
        "copy_badge": "Copy",
        "move_badge": "Move",
        "moved_to": "Moved",
        "copied_to": "Copied",
        "trashed": "Moved to Trash",
        "trash_failed": "Move to Trash failed",
        "drop_failed": "Operation failed",
        "extracting": "Extracting",
        "extracted_to": "Extracted to",
        "extract_failed": "Extract failed",
        "compressing": "Compressing",
        "compressed": "Created",
        "compress_failed": "Compress failed",
        "ejected": "Ejected",
        "eject_failed": "Unmount failed",
        "mounted": "Mounted",
        "empty_archive": "This archive is empty",
        "zstd_missing": "zstd tool not installed",
    },
    "zh": {
        "app_title": "文件",
        "search_placeholder": "搜索文件...",
        "list": "列表",
        "dual": "双栏",
        "preview": "预览",
        "pinned": "位置",
        "favorites": "收藏",
        "favorites_empty": "右键文件夹可添加收藏",
        "favorite_add": "收藏文件夹",
        "favorite_remove": "取消收藏",
        "favorite_short": "收藏",
        "favorited_short": "已收藏",
        "favorited_notice": "已添加到收藏",
        "unfavorited_notice": "已取消收藏",
        "open_tabs": "已打开标签",
        "drives": "磁盘驱动器",
        "drives_mounts": "设备与挂载",
        "bm_home": "主目录",
        "bm_desktop": "桌面",
        "bm_documents": "文档",
        "bm_downloads": "下载",
        "bm_root": "根目录 /",
        "bm_trash": "回收站",
        "col_name": "名称",
        "col_kind": "类型",
        "col_size": "大小",
        "col_modified": "修改时间",
        "clear": "清除",
        "filtered": "已筛选",
        "matches": "项匹配",
        "item": "项",
        "items": "项",
        "folder": "文件夹",
        "file": "文件",
        "dir_short": "目录",
        "no_matches": "未找到匹配文件",
        "empty_folder": "此文件夹为空",
        "no_selection": "未选择项目",
        "reflink_copy": "Reflink 克隆",
        "copy_path": "复制路径",
        "lines": "行",
        "binary_file": "二进制文件",
        "info": "信息",
        "modified": "修改时间",
        "location": "所在位置",
        "backend_ready": "Btrfs Reflink 就绪 · nuka-indexd",
        "selected": "已选",
        "copied_path": "已复制路径",
        "select_file_copy": "请先选择要复制的文件",
        "reflink_files_only": "Reflink 克隆仅适用于文件",
        "copied": "已复制",
        "copy_failed": "复制失败",
        "archive_readonly": "压缩包 · 只读浏览",
        "archive_entries": "项内容",
        "extract_here": "解压到当前目录",
        "extract_to_folder": "解压到文件夹",
        "browse_archive": "浏览压缩包",
        "close_archive": "退出",
        "compress_zip": "压缩为 .zip",
        "compress_tar_zst": "压缩为 .tar.zst",
        "open_item": "打开",
        "open_new_tab": "在新标签页打开",
        "quick_look": "快速预览",
        "move_to_trash": "移至回收站",
        "eject": "弹出",
        "copy_badge": "复制",
        "move_badge": "移动",
        "moved_to": "已移动",
        "copied_to": "已复制",
        "trashed": "已移至回收站",
        "trash_failed": "移至回收站失败",
        "drop_failed": "操作失败",
        "extracting": "正在解压",
        "extracted_to": "已解压至",
        "extract_failed": "解压失败",
        "compressing": "正在压缩",
        "compressed": "已创建",
        "compress_failed": "压缩失败",
        "ejected": "已安全弹出",
        "eject_failed": "卸载失败",
        "mounted": "已挂载",
        "empty_archive": "此压缩包为空",
        "zstd_missing": "未安装 zstd 工具",
    },
}

_HEX_COLOR_RE = re.compile(r"#([0-9a-fA-F]{6})\b")
_LIGHT_ICON_EXACT: dict[str, str] = {
    "#d4af37": "#9C7614",
    "#cfa93b": "#8C6810",
    "#7fb88a": "#256336",
    "#66cc8a": "#256336",
    "#4fb585": "#2C8258",
    "#d9a044": "#B87D1B",
    "#d96b6b": "#A83333",
    "#e5b54f": "#8A5E10",
}


def _recolor_svg_for_light(svg_text: str) -> str:
    def _sub(match: re.Match[str]) -> str:
        raw = match.group(0).lower()
        if raw in _LIGHT_ICON_EXACT:
            return _LIGHT_ICON_EXACT[raw]
        hex_val = match.group(1)
        r = int(hex_val[0:2], 16)
        g = int(hex_val[2:4], 16)
        b = int(hex_val[4:6], 16)
        if max(r, g, b) - min(r, g, b) <= 32:
            lum = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0
            if lum >= 0.68:
                return "#242430"
            if lum >= 0.56:
                return "#424252"
            if lum >= 0.38:
                return "#5A5A6C"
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

IGNORED_SEARCH_DIRS = frozenset({
    ".git",
    "node_modules",
    "target",
    ".snapshots",
    "__pycache__",
    ".cache",
})

LANGUAGE_MAP: dict[str, str] = {
    "rs": "Rust",
    "toml": "TOML",
    "json": "JSON",
    "jsonc": "JSON",
    "qml": "QML",
    "py": "Python",
    "md": "Markdown",
    "markdown": "Markdown",
    "sh": "Shell",
    "zsh": "Shell",
    "bash": "Shell",
    "yaml": "YAML",
    "yml": "YAML",
    "lock": "Lockfile",
    "txt": "Plain Text",
    "cfg": "Config",
    "ini": "Config",
    "conf": "Config",
    "js": "JavaScript",
    "ts": "TypeScript",
    "c": "C",
    "h": "C Header",
    "cpp": "C++",
    "css": "CSS",
    "html": "HTML",
    "xml": "XML",
    "svg": "SVG",
}

CODE_EXTS = frozenset({"rs", "py", "qml", "sh", "zsh", "bash", "js", "ts", "c", "h", "cpp", "go", "java"})
CONFIG_EXTS = frozenset({"toml", "json", "jsonc", "yaml", "yml", "lock", "ini", "cfg", "conf", "nix"})
TEXT_EXTS = frozenset({"md", "markdown", "txt", "rst", "log", "csv"})
IMAGE_EXTS = frozenset({"png", "jpg", "jpeg", "webp", "svg", "gif", "bmp", "ico"})
THUMB_IMAGE_EXTS = frozenset({"png", "jpg", "jpeg", "webp", "bmp", "gif"})
ARCHIVE_EXTS = frozenset({"zip", "tar", "gz", "tgz", "xz", "txz", "zst", "tzst", "bz2", "tbz2", "7z", "rar"})
ARCHIVE_COMPOUND_EXTS = (".tar.gz", ".tar.xz", ".tar.bz2", ".tar.zst")
ARCHIVE_SINGLE_EXTS = frozenset({".zip", ".tar", ".tgz", ".txz", ".tbz2", ".tzst", ".7z"})
THUMB_MAX_FILE_BYTES = 64 * 1024 * 1024
TRASH_TARGET_SENTINEL = "__TRASH__"
ARCHIVE_ROOT_PREFIX = "archive_root::"
ARCHIVE_DIR_PREFIX = "archive_dir::"
_SUBPROC_FLAGS = getattr(subprocess, "CREATE_NO_WINDOW", 0) if os.name == "nt" else 0
_GIT_STATUS_PRIORITY = {"M": 4, "A": 3, "?": 2, "D": 1}


def _resolve_fonts() -> tuple[str, str]:
    """Select crisp Inter + JetBrains Mono on Linux, with clean Windows fallbacks."""
    if os.name == "nt":
        win_fonts = Path(os.environ.get("WINDIR", r"C:\Windows")) / "Fonts"
        for ttf in (
            "segoeui.ttf",
            "segoeuib.ttf",
            "seguisb.ttf",
            "CascadiaMono.ttf",
            "consola.ttf",
            "arial.ttf",
            "msyh.ttc",
        ):
            p = win_fonts / ttf
            if p.exists():
                QFontDatabase.addApplicationFont(str(p))

        available = set(QFontDatabase.families())
        ui_font = next(
            (f for f in ("Inter", "Inter Variable", "Segoe UI", "Microsoft YaHei UI", "Arial") if f in available),
            QGuiApplication.font().family(),
        )
        mono_font = next(
            (
                f
                for f in (
                    "JetBrains Mono",
                    "JetBrainsMono Nerd Font",
                    "Cascadia Mono",
                    "Consolas",
                    "Courier New",
                )
                if f in available
            ),
            ui_font,
        )
        cjk_fallbacks = [f for f in ("Microsoft YaHei UI", "Microsoft YaHei", "SimHei") if f in available]
        if cjk_fallbacks:
            QFont.insertSubstitutions(ui_font, cjk_fallbacks)
            QFont.insertSubstitutions(mono_font, cjk_fallbacks)
        return ui_font, mono_font

    return "Inter", "JetBrains Mono"


def _find_cli_binary(name: str) -> str | None:
    """Locate a compiled NukaOS Rust CLI binary (`nuka-files` or `nuka-indexd`)."""
    on_path = shutil.which(name)
    if on_path:
        return on_path
    exe = f"{name}.exe" if os.name == "nt" else name
    repo_root = SCRIPT_DIR.parent.parent
    for profile in ("release", "debug"):
        candidate = repo_root / "target" / profile / exe
        if candidate.is_file():
            return str(candidate)
    return None


def format_bytes(num_bytes: int) -> str:
    """Match `nuka_ui::format_bytes` human-readable byte sizing."""
    if num_bytes < 1024:
        return f"{num_bytes} B"
    val = float(num_bytes)
    for unit in ("KB", "MB", "GB", "TB"):
        val /= 1024.0
        if val < 1024.0 or unit == "TB":
            if val >= 100.0:
                return f"{val:.0f} {unit}"
            return f"{val:.1f} {unit}"
    return f"{num_bytes} B"


def format_mtime(mtime_sec: int, now_ts: float | None = None, is_zh: bool = False) -> str:
    """Format timestamp cleanly in Arke style (`Today HH:MM`, `Yesterday HH:MM`, or ISO date)."""
    if mtime_sec <= 0:
        return "—"
    try:
        dt = datetime.fromtimestamp(mtime_sec)
        now = datetime.fromtimestamp(now_ts) if now_ts is not None else datetime.now()
        delta_days = (now.date() - dt.date()).days
        if delta_days == 0:
            return f"{'今天' if is_zh else 'Today'} {dt.strftime('%H:%M')}"
        if delta_days == 1:
            return f"{'昨天' if is_zh else 'Yesterday'} {dt.strftime('%H:%M')}"
        if dt.year == now.year:
            return dt.strftime("%m-%d  %H:%M") if is_zh else dt.strftime("%b %d  %H:%M")
        return dt.strftime("%Y-%m-%d")
    except (OSError, OverflowError, ValueError):
        return "—"


def is_supported_archive(path: Path) -> bool:
    """Return True if path has a browsable/extractable archive extension."""
    low = path.name.lower()
    if any(low.endswith(sfx) for sfx in ARCHIVE_COMPOUND_EXTS):
        return True
    return path.suffix.lower() in ARCHIVE_SINGLE_EXTS


def archive_base_stem(path: Path) -> str:
    """Strip single or compound archive extensions (`.tar.zst` -> stem)."""
    low = path.name.lower()
    for sfx in ARCHIVE_COMPOUND_EXTS:
        if low.endswith(sfx):
            stem = path.name[: -len(sfx)]
            return stem or path.stem or "extracted"
    return path.stem or "extracted"


def classify_file(path: Path, is_dir: bool, is_zh: bool = False) -> tuple[str, str, str]:
    """Return `(ext, kind, icon_name)` aligned with `DirRow`."""
    if is_dir:
        label = "文件夹" if is_zh else "Folder"
        return label, label, "folder-gold"
    low_name = path.name.lower()
    for sfx in ARCHIVE_COMPOUND_EXTS:
        if low_name.endswith(sfx):
            tag = sfx.lstrip(".").upper()
            return tag, tag, "file-archive"
    raw_ext = path.suffix.lstrip(".").lower()
    if not raw_ext:
        label = "文件" if is_zh else "File"
        return label, label, "file"
    ext_upper = raw_ext.upper()
    kind = LANGUAGE_MAP.get(raw_ext, ext_upper)
    if raw_ext in CODE_EXTS:
        icon = "file-code"
    elif raw_ext in CONFIG_EXTS:
        icon = "file-config"
    elif raw_ext in TEXT_EXTS:
        icon = "file-text"
    elif raw_ext in IMAGE_EXTS:
        icon = "file-image"
    elif raw_ext in ARCHIVE_EXTS:
        icon = "file-archive"
    else:
        icon = "file"
    return ext_upper, kind, icon


def list_directory_rows(
    directory: Path,
    show_hidden: bool = False,
    sort_key: str = "name",
    sort_asc: bool = True,
    is_zh: bool = False,
    git_map: dict[str, str] | None = None,
) -> list[dict]:
    """Read a real directory into `DirRow`-aligned dictionaries (folders first)."""
    rows: list[dict] = []
    try:
        entries = list(os.scandir(directory))
    except OSError:
        return rows

    now_ts = datetime.now().timestamp()
    for entry in entries:
        name = entry.name
        if not show_hidden and name.startswith("."):
            continue
        try:
            st = entry.stat(follow_symlinks=False)
            is_dir = entry.is_dir(follow_symlinks=True)
            size_bytes = 0 if is_dir else int(st.st_size)
            mtime_sec = int(st.st_mtime)
        except OSError:
            is_dir = False
            size_bytes = 0
            mtime_sec = 0

        full_path = Path(entry.path)
        ext, kind, icon_name = classify_file(full_path, is_dir, is_zh=is_zh)
        raw_ext = full_path.suffix.lstrip(".").lower()
        norm_key = os.path.normcase(os.path.normpath(str(full_path)))
        git_status = git_map.get(norm_key, "") if git_map else ""
        rows.append({
            "name": name,
            "path": str(full_path),
            "is_dir": is_dir,
            "size_bytes": size_bytes,
            "size_display": "—" if is_dir else format_bytes(size_bytes),
            "mtime_sec": mtime_sec,
            "mtime_display": format_mtime(mtime_sec, now_ts, is_zh=is_zh),
            "ext": ext,
            "kind": kind,
            "icon_name": icon_name,
            "rel_hint": "",
            "is_thumb_image": (not is_dir) and (raw_ext in THUMB_IMAGE_EXTS),
            "is_archive": (not is_dir) and is_supported_archive(full_path),
            "is_virtual": False,
            "inner_path": "",
            "gitStatus": git_status,
        })

    return sort_rows(rows, sort_key, sort_asc)


def sort_rows(rows: list[dict], sort_key: str, sort_asc: bool) -> list[dict]:
    """Sort rows keeping folders before files, respecting column and direction."""
    dirs = [r for r in rows if r["is_dir"]]
    files = [r for r in rows if not r["is_dir"]]

    def key_fn(row: dict):
        if sort_key == "size":
            return (row["size_bytes"], row["name"].lower())
        if sort_key == "modified":
            return (row["mtime_sec"], row["name"].lower())
        if sort_key == "kind":
            return (row["kind"].lower(), row["name"].lower())
        return row["name"].lower()

    dirs.sort(key=key_fn, reverse=not sort_asc)
    files.sort(key=key_fn, reverse=not sort_asc)
    return dirs + files


def _score_filename(name_lower: str, needle: str) -> int | None:
    """Match `nuka-indexd` filename scoring semantics."""
    if not needle:
        return 10
    if name_lower == needle:
        return 1000
    if name_lower.startswith(needle):
        return 800 - len(name_lower)
    pos = name_lower.find(needle)
    if pos >= 0:
        return 500 - pos
    if " " in needle:
        parts = needle.split()
        if all(part in name_lower for part in parts):
            return 350
    idx = 0
    for ch in name_lower:
        if idx < len(needle) and ch == needle[idx]:
            idx += 1
    if idx == len(needle):
        return 150 - len(name_lower)
    return None


def _parse_search_query(raw_query: str) -> tuple[str, str | None, bool]:
    """Parse `ext:rs` / `type:dir` / `is:dir` shorthands matching `nuka-indexd`."""
    ext_filter: str | None = None
    dirs_only = False
    terms: list[str] = []
    for tok in raw_query.strip().split():
        low = tok.lower()
        if low.startswith("ext:"):
            clean = low[4:].lstrip(".")
            if clean:
                ext_filter = clean
        elif low in ("type:dir", "is:dir"):
            dirs_only = True
        else:
            terms.append(low)
    return " ".join(terms), ext_filter, dirs_only


def _escape_code_text(text: str) -> str:
    """Escape HTML while preserving spaces cleanly in Qt RichText."""
    return html.escape(text).replace(" ", "&nbsp;")


def _syntax_colors(is_dark: bool) -> dict[str, str]:
    if is_dark:
        return {
            "comment": "#696979",
            "accent": "#E2C360",
            "key": "#ECECF3",
            "punct": "#7C7C8C",
            "plain": "#C8C8D4",
            "string": "#8EB897",
            "literal": "#D6B458",
            "symbol": "#8F8F9F",
            "number": "#CFA75A",
            "ident": "#DCDCE6",
        }
    return {
        "comment": "#7A7A8C",
        "accent": "#9C7614",
        "key": "#1A1A22",
        "punct": "#5E5E70",
        "plain": "#2C2C38",
        "string": "#2E6B3E",
        "literal": "#8A5E14",
        "symbol": "#5E5E70",
        "number": "#8A5E14",
        "ident": "#1C1C24",
    }


def _highlight_code_line(line: str, language: str, is_dark: bool = True) -> str:
    """Produce subtle matte Obsidian/Alabaster-Gold-Sage syntax-tinted rich text for a single line."""
    raw = line.replace("\t", "    ")
    if not raw:
        return "&nbsp;"
    stripped = raw.lstrip()
    sc = _syntax_colors(is_dark)

    # Pure comment lines
    if (
        (language in ("TOML", "Python", "Shell", "YAML", "Config") and stripped.startswith("#"))
        or (language in ("Rust", "QML", "JavaScript", "TypeScript", "C", "C++") and stripped.startswith("//"))
    ):
        return f'<span style="color:{sc["comment"]};">{_escape_code_text(raw)}</span>'

    # Markdown headings
    if language == "Markdown" and stripped.startswith("#"):
        return f'<span style="color:{sc["accent"]};font-weight:600;">{_escape_code_text(raw)}</span>'

    # TOML section headers `[workspace]`
    if language == "TOML" and stripped.startswith("[") and stripped.endswith("]"):
        return f'<span style="color:{sc["accent"]};font-weight:600;">{_escape_code_text(raw)}</span>'

    # TOML / YAML / INI key = value
    if language == "TOML" and "=" in raw:
        key_part, sep, val_part = raw.partition("=")
        val_html = _highlight_value_tokens(val_part, is_dark=is_dark)
        return (
            f'<span style="color:{sc["key"]};">{_escape_code_text(key_part)}</span>'
            f'<span style="color:{sc["punct"]};">{_escape_code_text(sep)}</span>'
            f"{val_html}"
        )

    if language in ("Rust", "Python", "QML", "JavaScript", "TypeScript"):
        return _highlight_code_tokens(raw, language, is_dark=is_dark)

    return _highlight_value_tokens(raw, is_dark=is_dark)


_STRING_OR_COMMENT_RE = re.compile(r'("(?:[^"\\]|\\.)*"|\'(?:[^\'\\]|\\.)*\'|#.*$|//.*$|\b(?:true|false|null|None)\b|\b\d+(?:\.\d+)?\b)')
_CODE_KEYWORDS: dict[str, frozenset[str]] = {
    "Rust": frozenset({
        "pub", "fn", "let", "mut", "struct", "enum", "impl", "use", "mod",
        "match", "if", "else", "for", "in", "return", "const", "type", "self", "Self", "Ok", "Err", "Some", "None",
    }),
    "Python": frozenset({
        "def", "class", "import", "from", "return", "if", "elif", "else",
        "for", "in", "with", "as", "try", "except", "None", "True", "False", "self",
    }),
    "QML": frozenset({
        "import", "property", "readonly", "function", "signal", "var", "int",
        "string", "bool", "real", "id", "true", "false",
    }),
    "JavaScript": frozenset({"const", "let", "var", "function", "return", "if", "else", "export", "import"}),
    "TypeScript": frozenset({"const", "let", "var", "function", "return", "if", "else", "export", "import", "type", "interface"}),
}


def _highlight_value_tokens(segment: str, is_dark: bool = True) -> str:
    sc = _syntax_colors(is_dark)
    out: list[str] = []
    pos = 0
    for m in _STRING_OR_COMMENT_RE.finditer(segment):
        if m.start() > pos:
            out.append(f'<span style="color:{sc["plain"]};">{_escape_code_text(segment[pos:m.start()])}</span>')
        tok = m.group(0)
        if tok.startswith(("#", "//")):
            out.append(f'<span style="color:{sc["comment"]};">{_escape_code_text(tok)}</span>')
        elif tok.startswith(('"', "'")):
            out.append(f'<span style="color:{sc["string"]};">{_escape_code_text(tok)}</span>')
        else:
            out.append(f'<span style="color:{sc["literal"]};">{_escape_code_text(tok)}</span>')
        pos = m.end()
    if pos < len(segment):
        out.append(f'<span style="color:{sc["plain"]};">{_escape_code_text(segment[pos:])}</span>')
    return "".join(out) or "&nbsp;"


def _highlight_code_tokens(line: str, language: str, is_dark: bool = True) -> str:
    sc = _syntax_colors(is_dark)
    kws = _CODE_KEYWORDS.get(language, frozenset())
    token_re = re.compile(r'("(?:[^"\\]|\\.)*"|\'(?:[^\'\\]|\\.)*\'|//.*$|#.*$|\b[A-Za-z_][A-Za-z0-9_]*\b|\b\d+(?:\.\d+)?\b)')
    out: list[str] = []
    pos = 0
    for m in token_re.finditer(line):
        if m.start() > pos:
            out.append(f'<span style="color:{sc["symbol"]};">{_escape_code_text(line[pos:m.start()])}</span>')
        tok = m.group(0)
        if tok.startswith(("//", "#")):
            out.append(f'<span style="color:{sc["comment"]};">{_escape_code_text(tok)}</span>')
        elif tok.startswith(('"', "'")):
            out.append(f'<span style="color:{sc["string"]};">{_escape_code_text(tok)}</span>')
        elif tok in kws:
            out.append(f'<span style="color:{sc["accent"]};">{_escape_code_text(tok)}</span>')
        elif tok[0].isdigit():
            out.append(f'<span style="color:{sc["number"]};">{_escape_code_text(tok)}</span>')
        else:
            out.append(f'<span style="color:{sc["ident"]};">{_escape_code_text(tok)}</span>')
        pos = m.end()
    if pos < len(line):
        out.append(f'<span style="color:{sc["symbol"]};">{_escape_code_text(line[pos:])}</span>')
    return "".join(out) or "&nbsp;"


# ── 1. Freedesktop Async Thumbnail Cache Helpers ─────────────────────────────


def _get_thumbnail_cache_dir() -> Path:
    """Return Freedesktop `~/.cache/thumbnails/normal` on Linux, safe temp dir on Windows."""
    if os.name == "nt":
        cache_dir = Path(tempfile.gettempdir()) / "nuka-files-thumbnails" / "normal"
    else:
        xdg_cache = os.environ.get("XDG_CACHE_HOME")
        base = Path(xdg_cache) if xdg_cache else (Path.home() / ".cache")
        cache_dir = base / "thumbnails" / "normal"
    try:
        created = not cache_dir.exists()
        cache_dir.mkdir(parents=True, exist_ok=True)
        if created and os.name == "posix":
            os.chmod(cache_dir, 0o700)
    except OSError:
        pass
    return cache_dir


def _canonical_file_uri(path: Path) -> str:
    """Return canonical RFC `file://` URI matching Freedesktop thumbnail spec."""
    try:
        return path.resolve().as_uri()
    except (OSError, ValueError):
        return QUrl.fromLocalFile(str(path)).toString()


def _thumbnail_cache_path(src_path: Path, cache_dir: Path) -> tuple[str, Path]:
    uri = _canonical_file_uri(src_path)
    digest = hashlib.md5(uri.encode("utf-8")).hexdigest()
    return uri, cache_dir / f"{digest}.png"


def _generate_thumbnail_file(src_path: Path, cache_path: Path, uri: str, mtime_int: int) -> bool:
    """Generate a crisp 96x96 PNG thumbnail on a background thread (QImage is thread-safe)."""
    try:
        reader = QImageReader(str(src_path))
        reader.setAutoTransform(True)
        orig_size = reader.size()
        if orig_size.isValid() and (orig_size.width() > 96 or orig_size.height() > 96):
            scaled_sz = orig_size.scaled(96, 96, Qt.AspectRatioMode.KeepAspectRatio)
            if scaled_sz.width() > 0 and scaled_sz.height() > 0:
                reader.setScaledSize(scaled_sz)
        img = reader.read()
        if img.isNull():
            return False
        if img.width() > 96 or img.height() > 96:
            img = img.scaled(
                96,
                96,
                Qt.AspectRatioMode.KeepAspectRatio,
                Qt.TransformationMode.SmoothTransformation,
            )
        img.setText("Thumb::URI", uri)
        img.setText("Thumb::MTime", str(mtime_int))
        img.setText("Software", "Nuka Files")
        cache_path.parent.mkdir(parents=True, exist_ok=True)
        tmp_path = cache_path.with_name(f".{cache_path.stem}.{os.getpid()}.{threading.get_ident()}.tmp.png")
        saved = img.save(str(tmp_path), "PNG")
        if not saved or not tmp_path.is_file():
            try:
                tmp_path.unlink(missing_ok=True)
            except OSError:
                pass
            return False
        os.replace(tmp_path, cache_path)
        return True
    except Exception:  # noqa: BLE001
        return False


# ── 2. Archive Preview, Virtual Browse, Extract & Compress Helpers ───────────


def _sanitize_archive_rel(raw_name: str) -> str | None:
    """Normalize an archive member path and reject Zip Slip / absolute traversal."""
    cleaned = raw_name.replace("\\", "/").strip()
    while cleaned.startswith("./"):
        cleaned = cleaned[2:]
    cleaned = cleaned.lstrip("/").rstrip("/")
    if not cleaned:
        return None
    parts = [p for p in cleaned.split("/") if p and p != "."]
    if not parts or any(p == ".." for p in parts):
        return None
    return "/".join(parts)


def _list_zstd_tar_entries(archive_path: Path) -> list[dict]:
    """Read `.tar.zst` / `.tzst` entries via `zstandard`, `zstd -dc`, `bsdtar`, or `tar`."""
    try:
        import zstandard as zstd  # type: ignore[import-not-found]

        entries: list[dict] = []
        with archive_path.open("rb") as fh:
            dctx = zstd.ZstdDecompressor()
            with dctx.stream_reader(fh) as reader:
                with tarfile.open(fileobj=reader, mode="r|*") as tf:
                    for member in tf:
                        rel = _sanitize_archive_rel(member.name)
                        if not rel:
                            continue
                        entries.append({
                            "rel": rel,
                            "is_dir": member.isdir(),
                            "size": 0 if member.isdir() else int(member.size),
                            "mtime": int(member.mtime or 0),
                        })
        return entries
    except Exception:  # noqa: BLE001
        pass

    zstd_bin = shutil.which("zstd")
    if zstd_bin:
        try:
            proc = subprocess.Popen(
                [zstd_bin, "-dc", "--", str(archive_path)],
                stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
                creationflags=_SUBPROC_FLAGS,
            )
            entries = []
            assert proc.stdout is not None
            try:
                with tarfile.open(fileobj=proc.stdout, mode="r|*") as tf:
                    for member in tf:
                        rel = _sanitize_archive_rel(member.name)
                        if not rel:
                            continue
                        entries.append({
                            "rel": rel,
                            "is_dir": member.isdir(),
                            "size": 0 if member.isdir() else int(member.size),
                            "mtime": int(member.mtime or 0),
                        })
            finally:
                proc.stdout.close()
                proc.wait(timeout=5)
            return entries
        except Exception:  # noqa: BLE001
            pass

    for tool, args in (
        ("bsdtar", ["-tf", str(archive_path)]),
        ("tar", ["--zstd", "-tf", str(archive_path)]),
    ):
        exe = shutil.which(tool)
        if not exe:
            continue
        try:
            proc = subprocess.run(
                [exe, *args],
                capture_output=True,
                text=True,
                timeout=6.0,
                check=False,
                creationflags=_SUBPROC_FLAGS,
            )
            if proc.returncode == 0:
                entries = []
                for line in proc.stdout.splitlines():
                    is_dir = line.endswith("/")
                    rel = _sanitize_archive_rel(line)
                    if rel:
                        entries.append({"rel": rel, "is_dir": is_dir, "size": 0, "mtime": 0})
                return entries
        except (OSError, subprocess.SubprocessError):
            continue
    return []


def _list_7z_entries(archive_path: Path) -> list[dict]:
    """Read `.7z` entries via `7z` / `7zz` (`-slt` structured output) or `bsdtar`."""
    sevenz = shutil.which("7z") or shutil.which("7zz")
    if sevenz:
        try:
            proc = subprocess.run(
                [sevenz, "l", "-slt", "--", str(archive_path)],
                capture_output=True,
                text=True,
                timeout=6.0,
                check=False,
                creationflags=_SUBPROC_FLAGS,
            )
            if proc.returncode == 0:
                entries: list[dict] = []
                in_list = False
                cur: dict[str, str] = {}

                def _flush() -> None:
                    raw_p = cur.get("Path", "")
                    rel = _sanitize_archive_rel(raw_p)
                    if not rel:
                        return
                    is_dir = cur.get("Folder") == "+" or cur.get("Attributes", "").startswith("D")
                    try:
                        sz = 0 if is_dir else int(cur.get("Size", "0") or "0")
                    except ValueError:
                        sz = 0
                    entries.append({"rel": rel, "is_dir": is_dir, "size": sz, "mtime": 0})

                for line in proc.stdout.splitlines():
                    stripped = line.strip()
                    if stripped == "----------":
                        in_list = True
                        cur = {}
                        continue
                    if not in_list:
                        continue
                    if not stripped:
                        if cur:
                            _flush()
                            cur = {}
                        continue
                    if " = " in line:
                        k, _, v = line.partition(" = ")
                        cur[k.strip()] = v.strip()
                if cur:
                    _flush()
                return entries
        except (OSError, subprocess.SubprocessError):
            pass

    bsdtar = shutil.which("bsdtar")
    if bsdtar:
        try:
            proc = subprocess.run(
                [bsdtar, "-tf", str(archive_path)],
                capture_output=True,
                text=True,
                timeout=6.0,
                check=False,
                creationflags=_SUBPROC_FLAGS,
            )
            if proc.returncode == 0:
                entries = []
                for line in proc.stdout.splitlines():
                    is_dir = line.endswith("/")
                    rel = _sanitize_archive_rel(line)
                    if rel:
                        entries.append({"rel": rel, "is_dir": is_dir, "size": 0, "mtime": 0})
                return entries
        except (OSError, subprocess.SubprocessError):
            pass
    return []


def list_archive_entries(archive_path: Path) -> list[dict]:
    """List normalized entries inside `.zip`, `.tar*`, `.tar.zst`, or `.7z` archives."""
    low = archive_path.name.lower()
    entries: list[dict] = []
    try:
        if low.endswith(".zip"):
            with zipfile.ZipFile(archive_path, "r") as zf:
                for info in zf.infolist():
                    is_dir = info.is_dir() or info.filename.endswith("/")
                    rel = _sanitize_archive_rel(info.filename)
                    if not rel:
                        continue
                    try:
                        mtime = int(datetime(*info.date_time).timestamp())
                    except (ValueError, OSError, OverflowError):
                        mtime = 0
                    entries.append({
                        "rel": rel,
                        "is_dir": is_dir,
                        "size": 0 if is_dir else int(info.file_size),
                        "mtime": mtime,
                    })
            return entries

        if low.endswith((".tar.zst", ".tzst")):
            return _list_zstd_tar_entries(archive_path)

        if low.endswith(".7z"):
            return _list_7z_entries(archive_path)

        if low.endswith((".tar", ".tar.gz", ".tgz", ".tar.xz", ".txz", ".tar.bz2", ".tbz2")):
            with tarfile.open(archive_path, "r:*") as tf:
                for member in tf.getmembers():
                    rel = _sanitize_archive_rel(member.name)
                    if not rel:
                        continue
                    entries.append({
                        "rel": rel,
                        "is_dir": member.isdir(),
                        "size": 0 if member.isdir() else int(member.size),
                        "mtime": int(member.mtime or 0),
                    })
            return entries
    except (OSError, zipfile.BadZipFile, tarfile.TarError, EOFError):
        return []
    return entries


def build_archive_rows(
    archive_path: Path,
    all_entries: list[dict],
    inner_dir: str,
    sort_key: str = "name",
    sort_asc: bool = True,
    is_zh: bool = False,
) -> list[dict]:
    """Build directory rows for a virtual read-only view inside `archive_path` at `inner_dir`."""
    prefix = f"{inner_dir.strip('/')}/" if inner_dir.strip("/") else ""
    now_ts = datetime.now().timestamp()
    children_map: dict[str, dict] = {}

    for ent in all_entries:
        rel = ent["rel"]
        if prefix:
            if not rel.startswith(prefix):
                continue
            remainder = rel[len(prefix) :]
        else:
            remainder = rel
        if not remainder:
            continue
        if "/" in remainder:
            child_name = remainder.split("/", 1)[0]
            child_rel = f"{prefix}{child_name}"
            if child_name not in children_map:
                children_map[child_name] = {
                    "rel": child_rel,
                    "name": child_name,
                    "is_dir": True,
                    "size": 0,
                    "mtime": ent.get("mtime", 0),
                }
        else:
            existing = children_map.get(remainder)
            if existing is None or (not existing["is_dir"] and ent["is_dir"]):
                children_map[remainder] = {
                    "rel": rel,
                    "name": remainder,
                    "is_dir": bool(ent["is_dir"]),
                    "size": 0 if ent["is_dir"] else int(ent.get("size", 0)),
                    "mtime": int(ent.get("mtime", 0)),
                }

    rows: list[dict] = []
    for child in children_map.values():
        is_dir = bool(child["is_dir"])
        name = child["name"]
        size_bytes = int(child["size"])
        mtime_sec = int(child["mtime"])
        ext, kind, icon_name = classify_file(Path(name), is_dir, is_zh=is_zh)
        rows.append({
            "name": name,
            "path": f"archive://{archive_path}::{child['rel']}",
            "is_dir": is_dir,
            "size_bytes": size_bytes,
            "size_display": "—" if is_dir else format_bytes(size_bytes),
            "mtime_sec": mtime_sec,
            "mtime_display": format_mtime(mtime_sec, now_ts, is_zh=is_zh),
            "ext": ext,
            "kind": kind,
            "icon_name": icon_name,
            "rel_hint": "",
            "is_thumb_image": False,
            "is_archive": False,
            "is_virtual": True,
            "inner_path": child["rel"],
            "gitStatus": "",
        })
    return sort_rows(rows, sort_key, sort_asc)


def _safe_extract_tar_stream(tf: tarfile.TarFile, dest_dir: Path) -> int:
    """Safely extract tar members preventing Zip Slip / symlink escape."""
    dest_resolved = dest_dir.resolve()
    count = 0
    for member in tf:
        rel = _sanitize_archive_rel(member.name)
        if not rel:
            continue
        if member.issym() or member.islnk() or member.isdev():
            continue
        target = (dest_resolved / Path(rel)).resolve(strict=False)
        if target != dest_resolved and dest_resolved not in target.parents:
            continue
        if member.isdir():
            target.mkdir(parents=True, exist_ok=True)
            count += 1
        elif member.isfile():
            target.parent.mkdir(parents=True, exist_ok=True)
            src_f = tf.extractfile(member)
            if src_f is not None:
                with src_f, target.open("wb") as out_f:
                    shutil.copyfileobj(src_f, out_f, length=65536)
                count += 1
    return count


def _extract_archive_sync(archive_path: Path, dest_dir: Path) -> int:
    """Extract `.zip`, `.tar*`, `.tar.zst`, or `.7z` safely into `dest_dir`."""
    dest_dir.mkdir(parents=True, exist_ok=True)
    dest_resolved = dest_dir.resolve()
    low = archive_path.name.lower()

    if low.endswith(".zip"):
        count = 0
        with zipfile.ZipFile(archive_path, "r") as zf:
            for info in zf.infolist():
                rel = _sanitize_archive_rel(info.filename)
                if not rel:
                    continue
                target = (dest_resolved / Path(rel)).resolve(strict=False)
                if target != dest_resolved and dest_resolved not in target.parents:
                    continue
                if info.is_dir() or info.filename.endswith("/"):
                    target.mkdir(parents=True, exist_ok=True)
                else:
                    target.parent.mkdir(parents=True, exist_ok=True)
                    with zf.open(info, "r") as src_f, target.open("wb") as out_f:
                        shutil.copyfileobj(src_f, out_f, length=65536)
                count += 1
        return count

    if low.endswith((".tar.zst", ".tzst")):
        try:
            import zstandard as zstd  # type: ignore[import-not-found]

            with archive_path.open("rb") as fh:
                dctx = zstd.ZstdDecompressor()
                with dctx.stream_reader(fh) as reader:
                    with tarfile.open(fileobj=reader, mode="r|*") as tf:
                        return _safe_extract_tar_stream(tf, dest_resolved)
        except ImportError:
            pass

        zstd_bin = shutil.which("zstd")
        if zstd_bin:
            proc = subprocess.Popen(
                [zstd_bin, "-dc", "--", str(archive_path)],
                stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
                creationflags=_SUBPROC_FLAGS,
            )
            assert proc.stdout is not None
            try:
                with tarfile.open(fileobj=proc.stdout, mode="r|*") as tf:
                    count = _safe_extract_tar_stream(tf, dest_resolved)
            finally:
                proc.stdout.close()
                proc.wait(timeout=30)
            return count

        for tool, args in (
            ("bsdtar", ["-xf", str(archive_path), "-C", str(dest_resolved)]),
            ("tar", ["--zstd", "-xf", str(archive_path), "-C", str(dest_resolved)]),
        ):
            exe = shutil.which(tool)
            if exe:
                proc = subprocess.run(
                    [exe, *args],
                    capture_output=True,
                    text=True,
                    timeout=120,
                    check=False,
                    creationflags=_SUBPROC_FLAGS,
                )
                if proc.returncode == 0:
                    return 1
                raise RuntimeError(proc.stderr.strip() or f"{tool} exited {proc.returncode}")
        raise RuntimeError("zstd")

    if low.endswith(".7z"):
        sevenz = shutil.which("7z") or shutil.which("7zz")
        if sevenz:
            proc = subprocess.run(
                [sevenz, "x", "-y", f"-o{dest_resolved}", "--", str(archive_path)],
                capture_output=True,
                text=True,
                timeout=120,
                check=False,
                creationflags=_SUBPROC_FLAGS,
            )
            if proc.returncode == 0:
                return 1
            raise RuntimeError(proc.stderr.strip() or f"7z exited {proc.returncode}")
        bsdtar = shutil.which("bsdtar")
        if bsdtar:
            proc = subprocess.run(
                [bsdtar, "-xf", str(archive_path), "-C", str(dest_resolved)],
                capture_output=True,
                text=True,
                timeout=120,
                check=False,
                creationflags=_SUBPROC_FLAGS,
            )
            if proc.returncode == 0:
                return 1
            raise RuntimeError(proc.stderr.strip() or f"bsdtar exited {proc.returncode}")
        raise RuntimeError("7z / bsdtar not installed")

    with tarfile.open(archive_path, "r:*") as tf:
        return _safe_extract_tar_stream(tf, dest_resolved)


def _unique_archive_output(parent: Path, base_name: str, suffix: str) -> Path:
    candidate = parent / f"{base_name}{suffix}"
    idx = 2
    while candidate.exists():
        candidate = parent / f"{base_name}_{idx}{suffix}"
        idx += 1
    return candidate


def _compress_path_sync(src_path: Path, fmt: str) -> Path:
    """Compress a file or folder into `.zip` or `.tar.zst` in its parent directory."""
    parent = src_path.parent
    base_name = src_path.name if src_path.is_dir() else (src_path.stem or src_path.name)

    if fmt == "zip":
        out_path = _unique_archive_output(parent, base_name, ".zip")
        with zipfile.ZipFile(out_path, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
            if src_path.is_file():
                zf.write(src_path, arcname=src_path.name)
            else:
                for root_str, dirnames, filenames in os.walk(src_path):
                    root_p = Path(root_str)
                    rel_root = root_p.relative_to(parent)
                    if not dirnames and not filenames:
                        zf.writestr(f"{rel_root.as_posix().rstrip('/')}/", "")
                    for fname in filenames:
                        fp = root_p / fname
                        if fp.is_symlink():
                            continue
                        zf.write(fp, arcname=fp.relative_to(parent).as_posix())
        return out_path

    if fmt == "tar.zst":
        out_path = _unique_archive_output(parent, base_name, ".tar.zst")
        # 1. Try Python zstandard + stdlib tarfile
        try:
            import zstandard as zstd  # type: ignore[import-not-found]

            cctx = zstd.ZstdCompressor(level=3)
            with out_path.open("wb") as fh:
                with cctx.stream_writer(fh) as writer:
                    with tarfile.open(fileobj=writer, mode="w|") as tf:
                        tf.add(src_path, arcname=src_path.name)
            return out_path
        except ImportError:
            pass

        # 2. Try `tar --zstd` or `bsdtar --zstd`
        for tool, args in (
            ("bsdtar", ["--zstd", "-cf", str(out_path), "-C", str(parent), src_path.name]),
            ("tar", ["--zstd", "-cf", str(out_path), "-C", str(parent), src_path.name]),
        ):
            exe = shutil.which(tool)
            if exe:
                proc = subprocess.run(
                    [exe, *args],
                    capture_output=True,
                    text=True,
                    timeout=120,
                    check=False,
                    creationflags=_SUBPROC_FLAGS,
                )
                if proc.returncode == 0 and out_path.is_file():
                    return out_path
                out_path.unlink(missing_ok=True)

        # 3. Stream stdlib tarfile into `zstd` CLI
        zstd_bin = shutil.which("zstd")
        if zstd_bin:
            proc = subprocess.Popen(
                [zstd_bin, "-q", "-3", "-o", str(out_path)],
                stdin=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
                creationflags=_SUBPROC_FLAGS,
            )
            assert proc.stdin is not None
            try:
                with tarfile.open(fileobj=proc.stdin, mode="w|") as tf:
                    tf.add(src_path, arcname=src_path.name)
            finally:
                proc.stdin.close()
                rc = proc.wait(timeout=120)
            if rc == 0 and out_path.is_file():
                return out_path
            out_path.unlink(missing_ok=True)

        raise RuntimeError("zstd_missing")

    raise RuntimeError(f"Unsupported archive format: {fmt}")


# ── 3. Trash & Drag-and-Drop File Transfer Helpers ───────────────────────────


def _get_trash_dir() -> Path:
    """Freedesktop Trash files directory on Linux; safe temp trash dir on Windows."""
    if os.name == "posix":
        xdg_data = os.environ.get("XDG_DATA_HOME")
        base = Path(xdg_data) if xdg_data else (Path.home() / ".local" / "share")
        return base / "Trash" / "files"
    return Path(tempfile.gettempdir()) / "nuka-files-trash"


def _unique_dest_path(target_dir: Path, name: str) -> Path:
    """Return a non-colliding destination path inside `target_dir`."""
    candidate = target_dir / name
    if not candidate.exists():
        return candidate
    p = Path(name)
    stem = p.stem if p.suffix else name
    suffix = p.suffix
    idx = 2
    while candidate.exists():
        candidate = target_dir / f"{stem} ({idx}){suffix}"
        idx += 1
    return candidate


def _move_to_trash_sync(src: Path) -> tuple[bool, str]:
    """Safely move a file or folder to Freedesktop Trash (never permanent delete)."""
    if not src.exists():
        return False, "Not found"
    if os.name == "posix":
        gio = shutil.which("gio")
        if gio:
            try:
                proc = subprocess.run(
                    [gio, "trash", "--", str(src)],
                    capture_output=True,
                    text=True,
                    timeout=10.0,
                    check=False,
                )
                if proc.returncode == 0:
                    return True, ""
            except (OSError, subprocess.SubprocessError):
                pass
        trash_files = _get_trash_dir()
        trash_info = trash_files.parent / "info"
        try:
            trash_files.mkdir(parents=True, exist_ok=True)
            trash_info.mkdir(parents=True, exist_ok=True)
            dst = _unique_dest_path(trash_files, src.name)
            info_file = trash_info / f"{dst.name}.trashinfo"
            encoded_path = urllib.parse.quote(str(src.resolve()), safe="/")
            del_date = datetime.now().strftime("%Y-%m-%dT%H:%M:%S")
            info_file.write_text(
                f"[Trash Info]\nPath={encoded_path}\nDeletionDate={del_date}\n",
                encoding="utf-8",
                newline="\n",
            )
            try:
                shutil.move(str(src), str(dst))
            except OSError:
                info_file.unlink(missing_ok=True)
                raise
            return True, ""
        except OSError as exc:
            return False, str(exc)

    # Windows fallback: safe temp trash directory
    trash_files = _get_trash_dir()
    try:
        trash_files.mkdir(parents=True, exist_ok=True)
        dst = _unique_dest_path(trash_files, src.name)
        shutil.move(str(src), str(dst))
        return True, ""
    except OSError as exc:
        return False, str(exc)


def _copy_entry_sync(src: Path, dst: Path, nuka_files_bin: str | None = None) -> None:
    """Copy a file or directory using Btrfs reflink when available, else standard copy."""
    if src.is_file():
        if nuka_files_bin:
            try:
                proc = subprocess.run(
                    [nuka_files_bin, "copy", str(src), str(dst)],
                    capture_output=True,
                    text=True,
                    timeout=30.0,
                    check=False,
                    creationflags=_SUBPROC_FLAGS,
                )
                if proc.returncode == 0 and dst.exists():
                    return
            except (OSError, subprocess.SubprocessError):
                pass
        if os.name == "posix":
            try:
                proc = subprocess.run(
                    ["cp", "--reflink=auto", "--", str(src), str(dst)],
                    capture_output=True,
                    timeout=30.0,
                    check=False,
                )
                if proc.returncode == 0 and dst.exists():
                    return
            except (OSError, subprocess.SubprocessError):
                pass
        shutil.copy2(src, dst)
        return

    if os.name == "posix":
        try:
            proc = subprocess.run(
                ["cp", "-a", "--reflink=auto", "--", str(src), str(dst)],
                capture_output=True,
                timeout=60.0,
                check=False,
            )
            if proc.returncode == 0 and dst.exists():
                return
        except (OSError, subprocess.SubprocessError):
            pass
    shutil.copytree(src, dst)


# ── 4. Removable Drives & Remote Mounts Discovery (Linux lsblk/findmnt/gvfs) ─


_IGNORED_MOUNT_EXACT = frozenset({
    "/",
    "/boot",
    "/boot/efi",
    "/efi",
    "/home",
    "/var",
    "/usr",
    "/etc",
    "/tmp",
    "/dev",
    "/proc",
    "/sys",
    "/run",
    "/nix",
})
_NETWORK_FS_TYPES = frozenset({
    "cifs",
    "smb3",
    "nfs",
    "nfs4",
    "fuse.sshfs",
    "fuse.rclone",
    "fuse.mtpfs",
    "davfs",
    "fuse.davfs",
    "fuse.gvfsd-fuse",
})


def _format_gvfs_label(name: str) -> tuple[str, str]:
    """Turn a raw gvfs mount dirname into a clean `(label, fs_tag)` pair."""
    low = name.lower()
    if low.startswith("smb-share:"):
        kv = dict(part.split("=", 1) for part in name.split(":", 1)[1].split(",") if "=" in part)
        share = kv.get("share", "SMB")
        server = kv.get("server", "")
        return (f"{share} ({server})" if server else share), "SMB"
    if low.startswith("sftp:"):
        kv = dict(part.split("=", 1) for part in name.split(":", 1)[1].split(",") if "=" in part)
        host = kv.get("host", "SFTP")
        return host, "SFTP"
    if low.startswith("mtp:"):
        kv = dict(part.split("=", 1) for part in name.split(":", 1)[1].split(",") if "=" in part)
        host = urllib.parse.unquote(kv.get("host", "MTP Device")).replace("_", " ")
        return (host[:22] or "MTP Device"), "MTP"
    if low.startswith("ftp:"):
        kv = dict(part.split("=", 1) for part in name.split(":", 1)[1].split(",") if "=" in part)
        return kv.get("host", "FTP"), "FTP"
    return name[:24], "GVFS"


def _mount_usage_fields(mount_path: str, mounted_label: str = "Mounted") -> tuple[bool, float, int, str]:
    try:
        usage = shutil.disk_usage(mount_path)
        if usage.total > 0:
            ratio = min(max(usage.used / usage.total, 0.02), 1.0)
            pct = int(round(ratio * 100))
            free_str = format_bytes(usage.free)
            total_str = format_bytes(usage.total)
            return True, ratio, pct, f"{free_str} free / {total_str}"
    except OSError:
        pass
    return False, 0.0, 0, mounted_label


def _discover_extra_mounts(is_zh: bool = False) -> list[dict]:
    """Discover mounted removable drives & remote/GVFS mounts on Linux (clean no-op on Windows)."""
    if os.name != "posix":
        return []

    mounts_by_path: dict[str, dict] = {}
    user_name = os.environ.get("USER", "")
    uid_str = str(os.getuid()) if hasattr(os, "getuid") else ""
    media_prefixes = ("/run/media/", "/media/", "/mnt/")
    if user_name:
        media_prefixes = (f"/run/media/{user_name}/", "/run/media/", "/media/", "/mnt/")
    mounted_text = "已挂载" if is_zh else "Mounted"

    # 1. Discover removable / external block devices via `lsblk -J`
    lsblk_bin = shutil.which("lsblk")
    if lsblk_bin:
        try:
            proc = subprocess.run(
                [lsblk_bin, "-J", "-b", "-o", "NAME,LABEL,FSTYPE,MOUNTPOINT,MOUNTPOINTS,RM,HOTPLUG,TRAN,SIZE,MODEL"],
                capture_output=True,
                text=True,
                timeout=0.7,
                check=False,
            )
            if proc.returncode == 0 and proc.stdout.strip():
                data = json.loads(proc.stdout)

                def _walk_blk(node: dict, parent_rm: bool, parent_tran: str, parent_model: str) -> None:
                    rm = bool(node.get("rm")) or bool(node.get("hotplug")) or parent_rm
                    tran = str(node.get("tran") or parent_tran or "").lower()
                    model = str(node.get("model") or parent_model or "").strip()
                    mps: list[str] = []
                    raw_mps = node.get("mountpoints")
                    if isinstance(raw_mps, list):
                        mps.extend(str(m) for m in raw_mps if m)
                    elif node.get("mountpoint"):
                        mps.append(str(node["mountpoint"]))

                    for mp in mps:
                        if mp in _IGNORED_MOUNT_EXACT or mp.startswith(("/snap/", "/var/", "/sys/", "/proc/")):
                            continue
                        is_media_path = mp.startswith(media_prefixes)
                        is_removable = rm or tran in ("usb", "mmc", "sd")
                        if not (is_removable or is_media_path):
                            continue
                        if mp in mounts_by_path:
                            continue
                        label = str(node.get("label") or "").strip() or Path(mp).name or model or str(node.get("name", "Drive"))
                        fs_raw = str(node.get("fstype") or "").strip()
                        fs_type = "Btrfs" if fs_raw.lower() == "btrfs" else (fs_raw.upper() if fs_raw else "USB")
                        dev_name = str(node.get("name") or "")
                        dev_path = f"/dev/{dev_name}" if dev_name and not dev_name.startswith("/dev/") else dev_name
                        has_usage, ratio, pct, detail = _mount_usage_fields(mp, mounted_text)
                        is_usb = is_removable or tran == "usb"
                        mounts_by_path[mp] = {
                            "id": mp,
                            "label": label,
                            "fsType": fs_type,
                            "device": dev_path,
                            "mountPath": mp,
                            "kind": "usb" if is_usb else "drive",
                            "icon": "usb" if is_usb else "drive",
                            "hasUsage": has_usage,
                            "ratio": ratio,
                            "percent": pct,
                            "detail": detail,
                            "isGvfs": False,
                        }

                    for child in node.get("children") or []:
                        if isinstance(child, dict):
                            _walk_blk(child, rm, tran, model)

                for dev in data.get("blockdevices") or []:
                    if isinstance(dev, dict):
                        _walk_blk(dev, False, "", "")
        except (OSError, subprocess.SubprocessError, json.JSONDecodeError):
            pass

    # 2. Discover network & FUSE mounts via `findmnt -J`
    findmnt_bin = shutil.which("findmnt")
    if findmnt_bin:
        try:
            proc = subprocess.run(
                [findmnt_bin, "-J", "-o", "TARGET,SOURCE,FSTYPE,OPTIONS"],
                capture_output=True,
                text=True,
                timeout=0.7,
                check=False,
            )
            if proc.returncode == 0 and proc.stdout.strip():
                data = json.loads(proc.stdout)

                def _walk_fm(node: dict) -> None:
                    target = str(node.get("target") or "")
                    fstype = str(node.get("fstype") or "").lower()
                    source = str(node.get("source") or "")
                    if target and target not in _IGNORED_MOUNT_EXACT and target not in mounts_by_path:
                        if fstype == "fuse.gvfsd-fuse":
                            pass  # Individual shares are enumerated below
                        elif fstype in _NETWORK_FS_TYPES:
                            label = Path(target).name or source or target
                            fs_tag = fstype.replace("fuse.", "").upper()
                            has_usage, ratio, pct, detail = _mount_usage_fields(target, f"{fs_tag} · {mounted_text}")
                            mounts_by_path[target] = {
                                "id": target,
                                "label": label,
                                "fsType": fs_tag,
                                "device": source,
                                "mountPath": target,
                                "kind": "network",
                                "icon": "network",
                                "hasUsage": has_usage,
                                "ratio": ratio,
                                "percent": pct,
                                "detail": detail,
                                "isGvfs": False,
                            }
                    for ch in node.get("children") or []:
                        if isinstance(ch, dict):
                            _walk_fm(ch)

                for fs_node in data.get("filesystems") or []:
                    if isinstance(fs_node, dict):
                        _walk_fm(fs_node)
        except (OSError, subprocess.SubprocessError, json.JSONDecodeError):
            pass

    # 3. Enumerate GVFS user mounts (MTP / SMB / SFTP under `/run/user/$UID/gvfs`)
    if uid_str:
        gvfs_root = Path(f"/run/user/{uid_str}/gvfs")
        if gvfs_root.is_dir():
            try:
                for entry in os.scandir(gvfs_root):
                    if not entry.is_dir(follow_symlinks=False):
                        continue
                    mp = entry.path
                    if mp in mounts_by_path:
                        continue
                    label, fs_tag = _format_gvfs_label(entry.name)
                    has_usage, ratio, pct, detail = _mount_usage_fields(mp, f"{fs_tag} · {mounted_text}")
                    mounts_by_path[mp] = {
                        "id": mp,
                        "label": label,
                        "fsType": fs_tag,
                        "device": "",
                        "mountPath": mp,
                        "kind": "network",
                        "icon": "network" if fs_tag in ("SMB", "SFTP", "FTP") else "usb",
                        "hasUsage": has_usage,
                        "ratio": ratio,
                        "percent": pct,
                        "detail": detail,
                        "isGvfs": True,
                    }
            except OSError:
                pass

    return sorted(mounts_by_path.values(), key=lambda m: (m["kind"] != "usb", m["label"].lower()))


def _unmount_drive_sync(entry: dict) -> tuple[bool, str]:
    """Unmount a removable drive or network mount via `udisksctl` / `gio mount -u`."""
    if os.name != "posix":
        return False, "Unsupported on Windows"

    mount_path = str(entry.get("mountPath") or "")
    device = str(entry.get("device") or "")
    is_gvfs = bool(entry.get("isGvfs")) or ("/gvfs/" in mount_path)

    commands: list[list[str]] = []
    gio = shutil.which("gio")
    udisksctl = shutil.which("udisksctl")
    umount = shutil.which("umount")

    if is_gvfs or entry.get("kind") == "network":
        if gio and mount_path:
            commands.append([gio, "mount", "-u", mount_path])
        if umount and mount_path:
            commands.append([umount, mount_path])
    else:
        if udisksctl and device.startswith("/dev/"):
            commands.append([udisksctl, "unmount", "-b", device])
        if gio and mount_path:
            commands.append([gio, "mount", "-u", mount_path])
        if umount and mount_path:
            commands.append([umount, mount_path])

    last_err = "No unmount tool available"
    for cmd in commands:
        try:
            proc = subprocess.run(cmd, capture_output=True, text=True, timeout=8.0, check=False)
            if proc.returncode == 0:
                return True, ""
            last_err = (proc.stderr or proc.stdout).strip() or f"exit {proc.returncode}"
        except (OSError, subprocess.SubprocessError) as exc:
            last_err = str(exc)
    return False, last_err


# ── 5. Minimalist Git Status Helpers ─────────────────────────────────────────


def _find_git_root(directory: Path) -> Path | None:
    """Fast local upward walk to find enclosing Git repository root (0 subprocesses)."""
    cur = directory
    try:
        while True:
            if (cur / ".git").exists():
                return cur
            parent = cur.parent
            if parent == cur:
                return None
            cur = parent
    except OSError:
        return None


def _run_git_status_sync(repo_root: Path, git_bin: str) -> dict[str, str]:
    """Run `git status --porcelain=v1 -uall --ignored=no` (1.2s timeout) and build status map."""
    status_map: dict[str, str] = {}
    try:
        proc = subprocess.run(
            [git_bin, "-c", "core.quotePath=false", "status", "--porcelain=v1", "-uall", "--ignored=no"],
            cwd=str(repo_root),
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=1.2,
            check=False,
            creationflags=_SUBPROC_FLAGS,
        )
        if proc.returncode != 0:
            return status_map
    except (OSError, subprocess.SubprocessError):
        return status_map

    root_str = str(repo_root)
    root_norm = os.path.normcase(os.path.normpath(root_str))

    for raw_line in proc.stdout.splitlines():
        if len(raw_line) < 4:
            continue
        xy = raw_line[:2]
        rel = raw_line[3:].strip()
        if " -> " in rel:
            rel = rel.split(" -> ", 1)[1].strip()
        if len(rel) >= 2 and rel[0] == '"' and rel[-1] == '"':
            rel = rel[1:-1]
        rel = rel.rstrip("/")
        if not rel:
            continue

        if xy == "??":
            code = "?"
        elif "D" in xy:
            code = "D"
        elif any(ch in xy for ch in ("M", "R", "C", "U", "T")):
            code = "M"
        elif "A" in xy:
            code = "A"
        else:
            continue

        abs_str = os.path.normpath(os.path.join(root_str, rel.replace("/", os.sep)))
        norm_key = os.path.normcase(abs_str)
        prio = _GIT_STATUS_PRIORITY[code]
        prev = status_map.get(norm_key)
        if prev is None or prio > _GIT_STATUS_PRIORITY.get(prev, 0):
            status_map[norm_key] = code

        # Propagate highest-priority badge upward to ancestor folders inside the repo
        cur_dir = os.path.dirname(abs_str)
        while cur_dir:
            cur_norm = os.path.normcase(cur_dir)
            if cur_norm == root_norm or len(cur_norm) < len(root_norm):
                break
            prev_dir = status_map.get(cur_norm)
            if prev_dir is None or prio > _GIT_STATUS_PRIORITY.get(prev_dir, 0):
                status_map[cur_norm] = code
            nxt_dir = os.path.dirname(cur_dir)
            if nxt_dir == cur_dir:
                break
            cur_dir = nxt_dir

    return status_map


# ── Preview Builders ─────────────────────────────────────────────────────────


def read_virtual_archive_preview(
    archive_path: Path,
    all_entries: list[dict],
    row: dict | None,
    is_zh: bool = False,
) -> dict:
    """Build a clean read-only preview snippet when browsing inside an archive."""
    if row is None:
        return read_preview_snippet(archive_path, is_dark=True, is_zh=is_zh)
    inner_rel = str(row.get("inner_path") or row.get("name") or "")
    is_dir = bool(row.get("is_dir", False))
    if is_dir:
        children = build_archive_rows(archive_path, all_entries, inner_rel, sort_key="name", sort_asc=True, is_zh=is_zh)
        return {
            "hasTarget": True,
            "path": str(archive_path),
            "name": str(row.get("name") or archive_path.name),
            "size_bytes": 0,
            "size_display": f"{len(children)} 项" if is_zh else f"{len(children)} items",
            "is_dir": True,
            "is_binary": False,
            "is_image": False,
            "image_url": "",
            "is_archive": False,
            "archive_entries": [],
            "is_virtual": True,
            "line_count": len(children),
            "text_preview": "",
            "language_hint": "文件夹" if is_zh else "Folder",
            "icon_name": "folder-gold",
            "modified_display": str(row.get("mtime_display") or "—"),
            "code_lines": [],
            "dir_children": children[:16],
            "item_count": len(children),
            "parent_display": f"{archive_path.name}/{inner_rel}",
        }
    return {
        "hasTarget": True,
        "path": str(archive_path),
        "name": str(row.get("name") or archive_path.name),
        "size_bytes": int(row.get("size_bytes", 0)),
        "size_display": str(row.get("size_display") or "—"),
        "is_dir": False,
        "is_binary": True,
        "is_image": False,
        "image_url": "",
        "is_archive": False,
        "archive_entries": [],
        "is_virtual": True,
        "line_count": 0,
        "text_preview": "",
        "language_hint": str(row.get("kind") or ("压缩包项目" if is_zh else "Archive Entry")),
        "icon_name": str(row.get("icon_name") or "file"),
        "modified_display": str(row.get("mtime_display") or "—"),
        "code_lines": [],
        "dir_children": [],
        "item_count": 0,
        "parent_display": f"{archive_path.name}/{inner_rel}",
    }


def read_preview_snippet(
    path: Path,
    max_bytes: int = 16384,
    max_lines: int = 100,
    is_dark: bool = True,
    is_zh: bool = False,
) -> dict:
    """Build a `PreviewSnippet`-aligned dict for the collapsible right preview pane."""
    if not path.exists():
        return {
            "hasTarget": False,
            "path": "",
            "name": "未选择项目" if is_zh else "No selection",
            "size_bytes": 0,
            "size_display": "—",
            "is_dir": False,
            "is_binary": False,
            "is_image": False,
            "image_url": "",
            "is_archive": False,
            "archive_entries": [],
            "is_virtual": False,
            "line_count": 0,
            "text_preview": "",
            "language_hint": "None",
            "icon_name": "file",
            "modified_display": "—",
            "code_lines": [],
            "dir_children": [],
            "item_count": 0,
            "parent_display": "",
        }

    try:
        st = path.stat()
        mtime_display = format_mtime(int(st.st_mtime), is_zh=is_zh)
        size_bytes = int(st.st_size)
    except OSError:
        mtime_display = "—"
        size_bytes = 0

    is_dir = path.is_dir()
    _, kind, icon_name = classify_file(path, is_dir, is_zh=is_zh)
    parent_display = str(path.parent)

    if is_dir:
        children = list_directory_rows(path, show_hidden=False, sort_key="name", sort_asc=True, is_zh=is_zh)
        return {
            "hasTarget": True,
            "path": str(path),
            "name": path.name or str(path),
            "size_bytes": 0,
            "size_display": f"{len(children)} 项" if is_zh else f"{len(children)} items",
            "is_dir": True,
            "is_binary": False,
            "is_image": False,
            "image_url": "",
            "is_archive": False,
            "archive_entries": [],
            "is_virtual": False,
            "line_count": len(children),
            "text_preview": "",
            "language_hint": "文件夹" if is_zh else "Folder",
            "icon_name": "folder-gold",
            "modified_display": mtime_display,
            "code_lines": [],
            "dir_children": children[:16],
            "item_count": len(children),
            "parent_display": parent_display,
        }

    # Archive preview: list internal entries & expose 1-click Extract actions
    if is_supported_archive(path):
        all_entries = list_archive_entries(path)
        preview_rows = build_archive_rows(path, all_entries, "", sort_key="name", sort_asc=True, is_zh=is_zh)
        return {
            "hasTarget": True,
            "path": str(path),
            "name": path.name,
            "size_bytes": size_bytes,
            "size_display": format_bytes(size_bytes),
            "is_dir": False,
            "is_binary": False,
            "is_image": False,
            "image_url": "",
            "is_archive": True,
            "archive_entries": preview_rows[:20],
            "is_virtual": False,
            "line_count": len(all_entries),
            "text_preview": "",
            "language_hint": kind,
            "icon_name": "file-archive",
            "modified_display": mtime_display,
            "code_lines": [],
            "dir_children": [],
            "item_count": len(all_entries),
            "parent_display": parent_display,
        }

    ext = path.suffix.lstrip(".").lower()
    language_hint = LANGUAGE_MAP.get(ext, kind if kind not in ("File", "文件") else ("纯文本" if is_zh else "Plain Text"))

    # Image preview: display crisp scaled image in the right preview pane
    if ext in IMAGE_EXTS and size_bytes <= 32 * 1024 * 1024:
        return {
            "hasTarget": True,
            "path": str(path),
            "name": path.name,
            "size_bytes": size_bytes,
            "size_display": format_bytes(size_bytes),
            "is_dir": False,
            "is_binary": False,
            "is_image": True,
            "image_url": QUrl.fromLocalFile(str(path)).toString(),
            "is_archive": False,
            "archive_entries": [],
            "is_virtual": False,
            "line_count": 0,
            "text_preview": "",
            "language_hint": language_hint,
            "icon_name": icon_name,
            "modified_display": mtime_display,
            "code_lines": [],
            "dir_children": [],
            "item_count": 0,
            "parent_display": parent_display,
        }

    try:
        with path.open("rb") as f:
            raw_buf = f.read(max_bytes)
    except OSError as exc:
        raw_buf = f"Unable to read preview: {exc}".encode("utf-8")

    is_binary = b"\x00" in raw_buf
    if is_binary:
        return {
            "hasTarget": True,
            "path": str(path),
            "name": path.name,
            "size_bytes": size_bytes,
            "size_display": format_bytes(size_bytes),
            "is_dir": False,
            "is_binary": True,
            "is_image": False,
            "image_url": "",
            "is_archive": False,
            "archive_entries": [],
            "is_virtual": False,
            "line_count": 0,
            "text_preview": "",
            "language_hint": language_hint,
            "icon_name": icon_name,
            "modified_display": mtime_display,
            "code_lines": [],
            "dir_children": [],
            "item_count": 0,
            "parent_display": parent_display,
        }

    text = raw_buf.decode("utf-8", errors="replace")
    all_lines = text.splitlines()
    line_count = len(all_lines)
    code_lines = [
        {
            "num": str(idx + 1),
            "html": _highlight_code_line(line, language_hint, is_dark=is_dark),
        }
        for idx, line in enumerate(all_lines[:max_lines])
    ]
    return {
        "hasTarget": True,
        "path": str(path),
        "name": path.name,
        "size_bytes": size_bytes,
        "size_display": format_bytes(size_bytes),
        "is_dir": False,
        "is_binary": False,
        "is_image": False,
        "image_url": "",
        "is_archive": False,
        "archive_entries": [],
        "is_virtual": False,
        "line_count": line_count,
        "text_preview": text,
        "language_hint": language_hint,
        "icon_name": icon_name,
        "modified_display": mtime_display,
        "code_lines": code_lines,
        "dir_children": [],
        "item_count": 0,
        "parent_display": parent_display,
    }


def _detect_drive_info(ref_path: Path) -> dict:
    """Compute real disk usage for the NUKA_ROOT storage widget."""
    try:
        usage = shutil.disk_usage(ref_path if ref_path.exists() else Path.home())
        total = max(usage.total, 1)
        used = max(usage.used, 0)
        ratio = min(max(used / total, 0.02), 1.0)
        pct = int(round(ratio * 100))
        detail = f"{format_bytes(used)} / {format_bytes(total)} · {pct}%"
    except OSError:
        ratio = 0.28
        pct = 28
        detail = "142 GB / 512 GB · 28%"

    fs_type = "Btrfs"
    if os.name == "posix":
        try:
            mounts = Path("/proc/mounts").read_text(encoding="utf-8", errors="ignore").splitlines()
            for line in mounts:
                parts = line.split()
                if len(parts) >= 3 and parts[1] == "/":
                    fs_type = "Btrfs" if parts[2].lower() == "btrfs" else parts[2].upper()
                    break
        except OSError:
            pass

    return {
        "label": "NUKA_ROOT",
        "fsType": fs_type,
        "ratio": ratio,
        "percent": pct,
        "detail": detail,
        "mountPath": str(Path("/")) if os.name == "posix" else (ref_path.anchor or str(Path.home())),
    }


@dataclass
class PaneState:
    cwd: Path
    history_back: list[Path | tuple[Path, str]] = field(default_factory=list)
    history_forward: list[Path | tuple[Path, str]] = field(default_factory=list)
    show_hidden: bool = False
    sort_key: str = "name"
    sort_asc: bool = True
    selected_path: str = ""
    rows: list[dict] = field(default_factory=list)
    archive_path: Path | None = None
    archive_inner_dir: str = ""
    archive_entries: list[dict] = field(default_factory=list)

    @property
    def in_archive(self) -> bool:
        return self.archive_path is not None

    def _snapshot_loc(self) -> Path | tuple[Path, str]:
        if self.archive_path is not None:
            return (self.archive_path, self.archive_inner_dir)
        return self.cwd

    def _restore_loc(
        self,
        loc: Path | tuple[Path, str],
        is_zh: bool = False,
        git_map: dict[str, str] | None = None,
    ) -> None:
        if isinstance(loc, tuple):
            arch_p, inner_d = loc
            if arch_p.is_file():
                self.archive_path = arch_p
                self.archive_inner_dir = inner_d
                self.cwd = arch_p.parent
                self.archive_entries = list_archive_entries(arch_p)
            else:
                self.archive_path = None
                self.archive_inner_dir = ""
                self.archive_entries = []
                self.cwd = arch_p.parent if arch_p.parent.is_dir() else Path.home()
        else:
            self.archive_path = None
            self.archive_inner_dir = ""
            self.archive_entries = []
            self.cwd = loc
        self.selected_path = ""
        self.reload(is_zh=is_zh, git_map=git_map)

    def reload(self, is_zh: bool = False, git_map: dict[str, str] | None = None) -> None:
        if self.archive_path is not None:
            if not self.archive_path.is_file():
                self.archive_path = None
                self.archive_inner_dir = ""
                self.archive_entries = []
            else:
                self.rows = build_archive_rows(
                    self.archive_path,
                    self.archive_entries,
                    self.archive_inner_dir,
                    self.sort_key,
                    self.sort_asc,
                    is_zh=is_zh,
                )
                valid_paths = {r["path"] for r in self.rows}
                if self.selected_path not in valid_paths:
                    self.selected_path = self.rows[0]["path"] if self.rows else ""
                return

        self.rows = list_directory_rows(
            self.cwd,
            self.show_hidden,
            self.sort_key,
            self.sort_asc,
            is_zh=is_zh,
            git_map=git_map,
        )
        valid_paths = {r["path"] for r in self.rows}
        if self.selected_path not in valid_paths:
            self.selected_path = self.rows[0]["path"] if self.rows else ""

    def apply_git_map(self, git_map: dict[str, str]) -> bool:
        """Patch `gitStatus` onto existing filesystem rows in-place; return True if anything changed."""
        if self.archive_path is not None:
            return False
        changed = False
        new_rows: list[dict] = []
        for row in self.rows:
            norm_key = os.path.normcase(os.path.normpath(row["path"]))
            new_st = git_map.get(norm_key, "")
            if row.get("gitStatus", "") != new_st:
                changed = True
                row = {**row, "gitStatus": new_st}
            new_rows.append(row)
        if changed:
            self.rows = new_rows
        return changed

    def navigate(self, target: Path, is_zh: bool = False, git_map: dict[str, str] | None = None) -> bool:
        resolved = target.resolve()
        if not resolved.is_dir():
            return False
        if self.archive_path is not None or resolved != self.cwd:
            self.history_back.append(self._snapshot_loc())
            self.history_forward.clear()
            self.archive_path = None
            self.archive_inner_dir = ""
            self.archive_entries = []
            self.cwd = resolved
            self.selected_path = ""
        self.reload(is_zh=is_zh, git_map=git_map)
        return True

    def open_archive(self, archive: Path, is_zh: bool = False) -> bool:
        resolved = archive.resolve()
        if not resolved.is_file() or not is_supported_archive(resolved):
            return False
        entries = list_archive_entries(resolved)
        self.history_back.append(self._snapshot_loc())
        self.history_forward.clear()
        self.archive_path = resolved
        self.archive_inner_dir = ""
        self.archive_entries = entries
        self.cwd = resolved.parent
        self.selected_path = ""
        self.reload(is_zh=is_zh)
        return True

    def navigate_archive_dir(self, inner_dir: str, is_zh: bool = False) -> bool:
        if self.archive_path is None:
            return False
        clean = inner_dir.strip("/")
        if clean != self.archive_inner_dir:
            self.history_back.append(self._snapshot_loc())
            self.history_forward.clear()
            self.archive_inner_dir = clean
            self.selected_path = ""
        self.reload(is_zh=is_zh)
        return True

    def exit_archive(self, is_zh: bool = False, git_map: dict[str, str] | None = None) -> bool:
        if self.archive_path is None:
            return False
        arch = self.archive_path
        self.history_back.append(self._snapshot_loc())
        self.history_forward.clear()
        self.archive_path = None
        self.archive_inner_dir = ""
        self.archive_entries = []
        self.cwd = arch.parent
        self.selected_path = str(arch)
        self.reload(is_zh=is_zh, git_map=git_map)
        return True

    def go_back(self, is_zh: bool = False, git_map: dict[str, str] | None = None) -> bool:
        if not self.history_back:
            return False
        prev = self.history_back.pop()
        self.history_forward.append(self._snapshot_loc())
        self._restore_loc(prev, is_zh=is_zh, git_map=git_map)
        return True

    def go_forward(self, is_zh: bool = False, git_map: dict[str, str] | None = None) -> bool:
        if not self.history_forward:
            return False
        nxt = self.history_forward.pop()
        self.history_back.append(self._snapshot_loc())
        self._restore_loc(nxt, is_zh=is_zh, git_map=git_map)
        return True

    def go_up(self, is_zh: bool = False, git_map: dict[str, str] | None = None) -> bool:
        if self.archive_path is not None:
            if self.archive_inner_dir:
                parent_inner = self.archive_inner_dir.rsplit("/", 1)[0] if "/" in self.archive_inner_dir else ""
                return self.navigate_archive_dir(parent_inner, is_zh=is_zh)
            return self.exit_archive(is_zh=is_zh, git_map=git_map)
        parent = self.cwd.parent
        if parent == self.cwd:
            return False
        return self.navigate(parent, is_zh=is_zh, git_map=git_map)

    @property
    def title(self) -> str:
        if self.archive_path is not None:
            return self.archive_path.name
        return self.cwd.name or str(self.cwd)


class FilesBridge(QObject):
    """Qt/QML state controller aligned with `crates/nuka-files/src/workspace.rs`."""

    workspaceChanged = Signal()
    previewChanged = Signal()
    searchChanged = Signal()
    statusChanged = Signal()
    themeChanged = Signal()
    localeChanged = Signal()
    thumbUpdated = Signal()
    mountsChanged = Signal()
    pickerChanged = Signal()

    # Internal thread-safe marshalling signals (emitted from worker threads)
    _thumbReadySig = Signal(str, int, str)
    _gitReadySig = Signal(str, object)
    _mountsReadySig = Signal(object)
    _bgOpDoneSig = Signal(bool, str, str)
    _searchReadySig = Signal(int, str, object)

    def __init__(
        self,
        initial_dir: Path | None = None,
        theme_override: str | None = None,
        lang_override: str | None = None,
        watch_config: bool = True,
        picker_mode: str = "",
        picker_title: str = "",
        picker_filters: str = "",
        picker_suggested_name: str = "",
        parent: QObject | None = None,
    ) -> None:
        super().__init__(parent)
        self._picker_mode: str = picker_mode.strip().lower()
        self._picker_title: str = picker_title.strip()
        self._picker_suggested_name: str = picker_suggested_name.strip()
        self._picker_save_name: str = self._picker_suggested_name
        self._picker_filters_raw: str = picker_filters.strip()
        self._picker_filter_patterns: list[str] = self._parse_picker_filters(self._picker_filters_raw)
        self._picker_filter_label: str = self._format_picker_filter_label(self._picker_filters_raw, self._picker_filter_patterns)
        self._picker_selected_paths: list[str] = []
        self._picker_result_emitted: bool = False
        self._picker_exit_code: int = 1
        self._shutting_down: bool = False
        self._ui_font, self._mono_font = _resolve_fonts()
        self._nuka_files_bin = _find_cli_binary("nuka-files")
        self._nuka_indexd_bin = _find_cli_binary("nuka-indexd")
        self._git_bin = shutil.which("git")
        self._theme_override: str | None = theme_override
        self._lang_override: str | None = lang_override
        self._is_dark: bool = _detect_theme_is_dark(theme_override)
        self._is_zh: bool = _detect_locale_is_zh(lang_override)
        self._light_icon_dir: Path | None = None
        self._light_icon_cache: dict[str, str] = {}

        # Background worker pools (thumbnails + git/mounts/archive IO)
        self._thumb_pool = ThreadPoolExecutor(max_workers=2, thread_name_prefix="nuka-thumb")
        self._io_pool = ThreadPoolExecutor(max_workers=2, thread_name_prefix="nuka-io")
        self._thumb_cache_dir = _get_thumbnail_cache_dir()
        self._thumb_version: int = 0
        self._thumb_ready: dict[str, tuple[int, str]] = {}
        self._thumb_inflight: set[str] = set()
        self._thumb_failed: set[str] = set()
        self._thumb_coalesce = QTimer(self)
        self._thumb_coalesce.setSingleShot(True)
        self._thumb_coalesce.setInterval(35)
        self._thumb_coalesce.timeout.connect(self._flush_thumb_updates)

        # Debounced per-repo Git status cache
        self._git_cache: dict[str, tuple[float, dict[str, str]]] = {}
        self._git_inflight: set[str] = set()
        self._git_pending_roots: dict[str, Path] = {}
        self._git_debounce = QTimer(self)
        self._git_debounce.setSingleShot(True)
        self._git_debounce.setInterval(55)
        self._git_debounce.timeout.connect(self._dispatch_git_jobs)

        # Removable drives & remote mounts discovery state
        self._extra_mounts: list[dict] = []
        self._mounts_inflight: bool = False
        self._mounts_timer = QTimer(self)
        self._mounts_timer.setInterval(6000)
        self._mounts_timer.timeout.connect(self.refreshMounts)

        # Connect worker completion signals via QueuedConnection to stay strictly on GUI thread
        self._thumbReadySig.connect(self._on_thumb_ready, Qt.ConnectionType.QueuedConnection)
        self._gitReadySig.connect(self._on_git_ready, Qt.ConnectionType.QueuedConnection)
        self._mountsReadySig.connect(self._on_mounts_ready, Qt.ConnectionType.QueuedConnection)
        self._bgOpDoneSig.connect(self._on_bg_op_done, Qt.ConnectionType.QueuedConnection)
        self._searchReadySig.connect(self._on_search_ready, Qt.ConnectionType.QueuedConnection)

        # Debounced async search state (queries resident `nuka-indexd` UDS socket off UI thread)
        self._show_hidden: bool = False
        self._search_seq: int = 0
        self._search_debounce = QTimer(self)
        self._search_debounce.setSingleShot(True)
        self._search_debounce.setInterval(75)
        self._search_debounce.timeout.connect(self._dispatch_async_search)

        app = QGuiApplication.instance()
        if app is not None:
            app.aboutToQuit.connect(self.shutdown)
        atexit.register(self.shutdown)

        start_dir = (initial_dir or Path.cwd()).resolve()
        if not start_dir.is_dir():
            start_dir = Path.home().resolve()

        self._bookmarks = self._build_bookmarks()
        self._favorites: list[str] = self._load_favorites()
        primary = PaneState(cwd=start_dir)
        primary.reload(is_zh=self._is_zh)
        self._tabs: list[PaneState] = [primary]
        self._active_tab: int = 0

        # Secondary pane for Dual-Pane split view
        crates_sibling = start_dir / "crates"
        secondary_dir = crates_sibling if crates_sibling.is_dir() else start_dir
        self._right_pane = PaneState(cwd=secondary_dir)
        self._right_pane.reload(is_zh=self._is_zh)

        self._dual_pane: bool = False
        self._active_pane: int = 0  # 0 = left/primary tab, 1 = right split pane
        self._show_preview: bool = True

        self._search_query: str = ""
        self._search_rows: list[dict] = []
        self._search_engine_label: str = "nuka-indexd"
        self._drive_info: dict = _detect_drive_info(start_dir)
        self._status_notice: str = ""
        self._preview: dict = {}

        self._notice_timer = QTimer(self)
        self._notice_timer.setSingleShot(True)
        self._notice_timer.setInterval(3500)
        self._notice_timer.timeout.connect(self._clear_notice)

        self._watcher: QFileSystemWatcher | None = None
        self._watch_debounce = QTimer(self)
        self._watch_debounce.setSingleShot(True)
        self._watch_debounce.setInterval(80)
        self._watch_debounce.timeout.connect(self._reload_runtime_config)
        if watch_config:
            self._setup_config_watcher()
            if os.name == "posix":
                self.refreshMounts()
                self._mounts_timer.start()

        self._refresh_preview()
        self._schedule_git_for_visible_panes()

    @Slot()
    def shutdown(self) -> None:
        if self._shutting_down:
            return
        self._shutting_down = True
        for timer in (
            self._thumb_coalesce,
            self._git_debounce,
            self._mounts_timer,
            self._notice_timer,
            self._watch_debounce,
            self._search_debounce,
        ):
            try:
                timer.stop()
            except RuntimeError:
                pass
        self._thumb_pool.shutdown(wait=False, cancel_futures=True)
        self._io_pool.shutdown(wait=False, cancel_futures=True)
        self._cleanup_icon_cache()

    def _cleanup_icon_cache(self) -> None:
        if self._light_icon_dir is not None and self._light_icon_dir.exists():
            shutil.rmtree(self._light_icon_dir, ignore_errors=True)
            self._light_icon_dir = None

    # ── Async Worker Callbacks (Main Thread) ────────────────────────────────

    @Slot()
    def _flush_thumb_updates(self) -> None:
        if self._shutting_down:
            return
        self._thumb_version += 1
        self.thumbUpdated.emit()

    @Slot(str, int, str)
    def _on_thumb_ready(self, norm_path: str, mtime_int: int, url_str: str) -> None:
        self._thumb_inflight.discard(norm_path)
        if self._shutting_down:
            return
        if url_str:
            self._thumb_ready[norm_path] = (mtime_int, url_str)
            if not self._thumb_coalesce.isActive():
                self._thumb_coalesce.start()
        else:
            self._thumb_failed.add(norm_path)

    def _get_cached_git_map(self, directory: Path) -> dict[str, str] | None:
        if not self._git_bin:
            return None
        repo_root = _find_git_root(directory)
        if repo_root is None:
            return None
        key = os.path.normcase(str(repo_root))
        entry = self._git_cache.get(key)
        if entry is None:
            return None
        ts, data = entry
        if (time.monotonic() - ts) > 4.0:
            return data  # Return stale data immediately while refresh runs
        return data

    def _schedule_git_for_dir(self, directory: Path, force: bool = False) -> None:
        if self._shutting_down or not self._git_bin:
            return
        repo_root = _find_git_root(directory)
        if repo_root is None:
            return
        key = os.path.normcase(str(repo_root))
        if not force:
            cached = self._git_cache.get(key)
            if cached is not None and (time.monotonic() - cached[0]) <= 4.0:
                return
        if key in self._git_inflight:
            return
        self._git_pending_roots[key] = repo_root
        self._git_debounce.start()

    def _schedule_git_for_visible_panes(self, force: bool = False) -> None:
        left = self._current_left_pane()
        if not left.in_archive:
            self._schedule_git_for_dir(left.cwd, force=force)
        if self._dual_pane and not self._right_pane.in_archive:
            self._schedule_git_for_dir(self._right_pane.cwd, force=force)

    @Slot()
    def _dispatch_git_jobs(self) -> None:
        if self._shutting_down or not self._git_bin:
            return
        pending = list(self._git_pending_roots.items())
        self._git_pending_roots.clear()
        git_bin = self._git_bin
        for key, repo_root in pending:
            if key in self._git_inflight:
                continue
            self._git_inflight.add(key)

            def _job(k: str = key, rr: Path = repo_root, gb: str = git_bin) -> None:
                result = _run_git_status_sync(rr, gb)
                if not self._shutting_down:
                    self._gitReadySig.emit(k, result)

            try:
                self._io_pool.submit(_job)
            except RuntimeError:
                self._git_inflight.discard(key)

    @Slot(str, object)
    def _on_git_ready(self, repo_key: str, status_map: object) -> None:
        self._git_inflight.discard(repo_key)
        if self._shutting_down or not isinstance(status_map, dict):
            return
        self._git_cache[repo_key] = (time.monotonic(), status_map)
        changed = False
        for pane in (*self._tabs, self._right_pane):
            if pane.in_archive:
                continue
            rr = _find_git_root(pane.cwd)
            if rr is not None and os.path.normcase(str(rr)) == repo_key:
                if pane.apply_git_map(status_map):
                    changed = True
        if self._search_rows:
            new_search: list[dict] = []
            for row in self._search_rows:
                nk = os.path.normcase(os.path.normpath(row["path"]))
                ns = status_map.get(nk, row.get("gitStatus", ""))
                if ns != row.get("gitStatus", ""):
                    changed = True
                    row = {**row, "gitStatus": ns}
                new_search.append(row)
            self._search_rows = new_search
        if changed:
            self.workspaceChanged.emit()

    @Slot(object)
    def _on_mounts_ready(self, mounts: object) -> None:
        self._mounts_inflight = False
        if self._shutting_down or not isinstance(mounts, list):
            return
        if mounts != self._extra_mounts:
            self._extra_mounts = mounts
            self.mountsChanged.emit()

    @Slot(bool, str, str)
    def _on_bg_op_done(self, ok: bool, notice_msg: str, select_path: str) -> None:
        if self._shutting_down:
            return
        if ok:
            self._git_cache.clear()
            self._reload_all_panes()
            if select_path:
                pane = self._focused_pane()
                if not pane.in_archive and any(r["path"] == select_path for r in pane.rows):
                    pane.selected_path = select_path
            self._drive_info = _detect_drive_info(self._focused_pane().cwd)
            self.workspaceChanged.emit()
            self._refresh_preview()
            self.statusChanged.emit()
            self._schedule_git_for_visible_panes(force=True)
        if notice_msg:
            self._set_notice(notice_msg)

    def _reload_all_panes(self) -> None:
        for tab in self._tabs:
            tab.reload(is_zh=self._is_zh, git_map=self._get_cached_git_map(tab.cwd))
        self._right_pane.reload(is_zh=self._is_zh, git_map=self._get_cached_git_map(self._right_pane.cwd))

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
        new_dark = _detect_theme_is_dark(None)
        new_zh = _detect_locale_is_zh(None)
        if new_dark != self._is_dark:
            self._is_dark = new_dark
            self.themeChanged.emit()
            self._refresh_preview()
        if new_zh != self._is_zh:
            self._is_zh = new_zh
            self._on_locale_updated()

    def _on_locale_updated(self) -> None:
        self._reload_all_panes()
        if self._search_query.strip():
            self._run_search(self._search_query)
        self.localeChanged.emit()
        self.workspaceChanged.emit()
        self._refresh_preview()
        self.statusChanged.emit()
        if os.name == "posix":
            self.refreshMounts()

    def _tr(self, key: str) -> str:
        table = TRANSLATIONS["zh" if self._is_zh else "en"]
        return table.get(key, TRANSLATIONS["en"].get(key, key))

    def _palette(self) -> dict[str, str]:
        return DARK_PALETTE if self._is_dark else LIGHT_PALETTE

    def _build_bookmarks(self) -> list[dict]:
        home = Path.home().resolve()
        items = [
            ("bm_home", home, "home", False),
            ("bm_desktop", home / "Desktop", "desktop", True),
            ("bm_documents", home / "Documents", "documents", True),
            ("bm_downloads", home / "Downloads", "downloads", True),
        ]
        if os.name == "posix":
            items.append(("bm_root", Path("/"), "drive", False))
        result: list[dict] = []
        for label_key, p, icon, auto_create in items:
            # Always keep each place's distinct canonical path (never fall back missing Desktop/Documents to Home)
            target_str = str(p.resolve()) if p.exists() else os.path.normpath(str(p))
            result.append({
                "label_key": label_key,
                "path": target_str,
                "icon": icon,
                "auto_create": auto_create,
            })
        return result

    def _favorites_file(self) -> Path:
        return Path.home() / ".config" / "nuka" / "files-favorites.json"

    def _load_favorites(self) -> list[str]:
        cfg = self._favorites_file()
        if not cfg.is_file():
            return []
        try:
            raw = json.loads(cfg.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError):
            return []
        items = raw.get("favorites", raw) if isinstance(raw, dict) else raw
        if not isinstance(items, list):
            return []
        seen: set[str] = set()
        out: list[str] = []
        for entry in items:
            raw_p = entry.get("path", "") if isinstance(entry, dict) else str(entry)
            raw_p = raw_p.strip()
            if not raw_p:
                continue
            norm = os.path.normpath(raw_p)
            key = os.path.normcase(norm)
            if key not in seen:
                seen.add(key)
                out.append(norm)
        return out

    def _save_favorites(self) -> None:
        cfg = self._favorites_file()
        try:
            cfg.parent.mkdir(parents=True, exist_ok=True)
            payload = json.dumps({"favorites": self._favorites}, indent=2, ensure_ascii=False) + "\n"
            tmp = cfg.with_suffix(".json.tmp")
            tmp.write_text(payload, encoding="utf-8", newline="\n")
            tmp.replace(cfg)
        except OSError:
            pass

    def _current_left_pane(self) -> PaneState:
        return self._tabs[self._active_tab]

    def _focused_pane(self) -> PaneState:
        if self._dual_pane and self._active_pane == 1:
            return self._right_pane
        return self._current_left_pane()

    def _pane_by_index(self, pane_index: int) -> PaneState:
        return self._right_pane if pane_index == 1 else self._current_left_pane()

    def _set_notice(self, message: str) -> None:
        self._status_notice = message
        self.statusChanged.emit()
        if message:
            self._notice_timer.start()

    def _clear_notice(self) -> None:
        if self._status_notice:
            self._status_notice = ""
            self.statusChanged.emit()

    def _refresh_preview(self) -> None:
        pane = self._focused_pane()
        selected = pane.selected_path
        if pane.in_archive and pane.archive_path is not None:
            sel_row = next((r for r in pane.rows if r["path"] == selected), None)
            self._preview = read_virtual_archive_preview(
                pane.archive_path,
                pane.archive_entries,
                sel_row,
                is_zh=self._is_zh,
            )
        elif selected and not selected.startswith("archive://"):
            self._preview = read_preview_snippet(Path(selected), is_dark=self._is_dark, is_zh=self._is_zh)
        else:
            self._preview = read_preview_snippet(pane.cwd, is_dark=self._is_dark, is_zh=self._is_zh)
        # Enrich preview metadata with real Linux POSIX permissions & symlink target
        if isinstance(self._preview, dict) and self._preview.get("hasTarget") and not self._preview.get("is_virtual"):
            p_raw = self._preview.get("path", "")
            if p_raw:
                try:
                    import stat as _stat
                    pp = Path(p_raw)
                    lst = os.lstat(pp)
                    is_link = _stat.S_ISLNK(lst.st_mode)
                    link_target = os.readlink(pp) if is_link else ""
                    st = os.stat(pp) if is_link and pp.exists() else lst
                    mode_bits = _stat.S_IMODE(st.st_mode)
                    self._preview["mode_rwx"] = _stat.filemode(st.st_mode)
                    self._preview["mode_octal"] = f"{mode_bits:04o}"
                    self._preview["is_executable"] = bool(mode_bits & 0o111) and not bool(self._preview.get("is_dir"))
                    self._preview["symlink_target"] = link_target
                except OSError:
                    self._preview["mode_rwx"] = ""
                    self._preview["mode_octal"] = ""
                    self._preview["is_executable"] = False
                    self._preview["symlink_target"] = ""
        self.previewChanged.emit()

    def _query_indexd_uds(self, root: Path, query: str, limit: int = 80) -> list[dict] | None:
        """Sub-millisecond direct Unix Domain Socket query to resident Rust `nuka-indexd serve`."""
        if os.name != "posix":
            return None
        import socket as _socket

        sock_path = os.environ.get("NUKA_INDEXD_SOCK") or os.path.join(
            os.environ.get("XDG_RUNTIME_DIR") or "/tmp", "nuka", "indexd.sock"
        )
        if not os.path.exists(sock_path):
            return None
        try:
            with _socket.socket(_socket.AF_UNIX, _socket.SOCK_STREAM) as s:
                s.settimeout(0.35)
                s.connect(sock_path)
                req = json.dumps({"op": "query", "query": query, "root": str(root), "limit": limit}) + "\n"
                s.sendall(req.encode("utf-8"))
                chunks: list[bytes] = []
                while True:
                    chunk = s.recv(16384)
                    if not chunk:
                        break
                    chunks.append(chunk)
                    if b"\n" in chunk:
                        break
            raw_line = b"".join(chunks).split(b"\n", 1)[0].decode("utf-8", errors="replace").strip()
            if not raw_line:
                return None
            payload = json.loads(raw_line)
            if not isinstance(payload, dict) or not payload.get("ok"):
                return None
            raw_hits = payload.get("hits")
            if not isinstance(raw_hits, list):
                return None
            return self._materialize_indexd_hits(root, raw_hits)
        except (OSError, ValueError, json.JSONDecodeError):
            return None

    def _materialize_indexd_hits(self, root: Path, raw_hits: list[dict]) -> list[dict]:
        now_ts = datetime.now().timestamp()
        git_map = self._get_cached_git_map(root)
        rows: list[dict] = []
        for hit in raw_hits:
            hit_path = Path(hit.get("path", ""))
            is_dir = bool(hit.get("is_dir", False))
            size_bytes = int(hit.get("size", 0))
            mtime_sec = int(hit.get("mtime_sec", 0))
            ext, kind, icon_name = classify_file(hit_path, is_dir, is_zh=self._is_zh)
            try:
                rel_parent = str(hit_path.parent.relative_to(root))
                rel_hint = "" if rel_parent in ("", ".") else rel_parent.replace("\\", "/")
            except ValueError:
                rel_hint = ""
            raw_ext = hit_path.suffix.lstrip(".").lower()
            norm_key = os.path.normcase(os.path.normpath(str(hit_path)))
            rows.append({
                "name": hit.get("name", hit_path.name),
                "path": str(hit_path),
                "is_dir": is_dir,
                "size_bytes": size_bytes,
                "size_display": "—" if is_dir else format_bytes(size_bytes),
                "mtime_sec": mtime_sec,
                "mtime_display": format_mtime(mtime_sec, now_ts, is_zh=self._is_zh),
                "ext": ext,
                "kind": kind,
                "icon_name": icon_name,
                "rel_hint": rel_hint,
                "is_thumb_image": (not is_dir) and (raw_ext in THUMB_IMAGE_EXTS),
                "is_archive": (not is_dir) and is_supported_archive(hit_path),
                "is_virtual": False,
                "inner_path": "",
                "gitStatus": git_map.get(norm_key, "") if git_map else "",
            })
        return rows

    def _dispatch_async_search(self) -> None:
        q = self._search_query.strip()
        if not q:
            self._search_rows = []
            self.searchChanged.emit()
            self.workspaceChanged.emit()
            return
        self._search_seq += 1
        seq = self._search_seq
        root = self._focused_pane().cwd

        def _worker() -> None:
            hits = self._query_indexd_uds(root, q)
            engine_lbl = "nuka-indexd (uds)"
            if hits is None:
                hits = self._search_via_cli(root, q)
                engine_lbl = "nuka-indexd"
            if hits is None:
                hits = self._search_python_fallback(root, q)
                engine_lbl = "nuka-indexd (local)"
            if not self._shutting_down:
                self._searchReadySig.emit(seq, engine_lbl, hits)

        self._io_pool.submit(_worker)

    @Slot(int, str, object)
    def _on_search_ready(self, seq: int, engine_label: str, hits_obj: object) -> None:
        if self._shutting_down or seq != self._search_seq or not isinstance(hits_obj, list):
            return
        self._search_engine_label = engine_label
        self._search_rows = hits_obj
        pane = self._focused_pane()
        if hits_obj and pane.selected_path not in {r["path"] for r in hits_obj}:
            pane.selected_path = hits_obj[0]["path"]
            self._refresh_preview()
        self.searchChanged.emit()
        self.workspaceChanged.emit()
        self.statusChanged.emit()

    def _run_search(self, query: str) -> None:
        q = query.strip()
        if not q:
            self._search_seq += 1
            self._search_debounce.stop()
            self._search_rows = []
            self.searchChanged.emit()
            self.workspaceChanged.emit()
            return
        self._search_debounce.start()

    def _search_via_cli(self, root: Path, query: str) -> list[dict] | None:
        """Delegate fuzzy 3-gram search to compiled Rust `nuka-indexd` / `nuka-files` when available."""
        cmd: list[str] | None = None
        if self._nuka_indexd_bin:
            cmd = [self._nuka_indexd_bin, "--root", str(root), "query", query, "--limit", "80", "--json"]
            self._search_engine_label = "nuka-indexd"
        elif self._nuka_files_bin:
            cmd = [self._nuka_files_bin, "search", query, "--root", str(root), "--limit", "80", "--json"]
            self._search_engine_label = "nuka-files"
        else:
            return None

        try:
            proc = subprocess.run(
                cmd,
                capture_output=True,
                text=True,
                timeout=0.5,
                check=False,
            )
            if proc.returncode != 0 or not proc.stdout.strip():
                return None
            raw_hits = json.loads(proc.stdout)
            if not isinstance(raw_hits, list):
                return None
            now_ts = datetime.now().timestamp()
            rows: list[dict] = []
            for hit in raw_hits:
                hit_path = Path(hit.get("path", ""))
                is_dir = bool(hit.get("is_dir", False))
                size_bytes = int(hit.get("size", 0))
                mtime_sec = int(hit.get("mtime_sec", 0))
                ext, kind, icon_name = classify_file(hit_path, is_dir, is_zh=self._is_zh)
                try:
                    rel_parent = str(hit_path.parent.relative_to(root))
                    rel_hint = "" if rel_parent in ("", ".") else rel_parent.replace("\\", "/")
                except ValueError:
                    rel_hint = ""
                raw_ext = hit_path.suffix.lstrip(".").lower()
                git_map = self._get_cached_git_map(root)
                norm_key = os.path.normcase(os.path.normpath(str(hit_path)))
                rows.append({
                    "name": hit.get("name", hit_path.name),
                    "path": str(hit_path),
                    "is_dir": is_dir,
                    "size_bytes": size_bytes,
                    "size_display": "—" if is_dir else format_bytes(size_bytes),
                    "mtime_sec": mtime_sec,
                    "mtime_display": format_mtime(mtime_sec, now_ts, is_zh=self._is_zh),
                    "ext": ext,
                    "kind": kind,
                    "icon_name": icon_name,
                    "rel_hint": rel_hint,
                    "is_thumb_image": (not is_dir) and (raw_ext in THUMB_IMAGE_EXTS),
                    "is_archive": (not is_dir) and is_supported_archive(hit_path),
                    "is_virtual": False,
                    "inner_path": "",
                    "gitStatus": git_map.get(norm_key, "") if git_map else "",
                })
            return rows
        except (OSError, subprocess.SubprocessError, json.JSONDecodeError):
            return None

    def _search_python_fallback(self, root: Path, query: str) -> list[dict]:
        """Instant pure-Python fallback matching `nuka-indexd` scoring + `ext:` / `is:dir` filters."""
        needle, ext_filter, dirs_only = _parse_search_query(query)
        self._search_engine_label = "nuka-indexd (local)"
        scored: list[tuple[int, dict]] = []
        now_ts = datetime.now().timestamp()

        def walk(cur: Path, depth: int) -> None:
            if depth > 3 or len(scored) >= 400:
                return
            try:
                entries = list(os.scandir(cur))
            except OSError:
                return
            for entry in entries:
                name = entry.name
                if name.startswith(".") or name in IGNORED_SEARCH_DIRS:
                    continue
                try:
                    is_dir = entry.is_dir(follow_symlinks=False)
                except OSError:
                    continue
                entry_path = Path(entry.path)
                if dirs_only and not is_dir:
                    continue
                if ext_filter is not None:
                    if is_dir or entry_path.suffix.lstrip(".").lower() != ext_filter:
                        if is_dir:
                            walk(entry_path, depth + 1)
                        continue
                score = _score_filename(name.lower(), needle)
                if score is not None:
                    try:
                        st = entry.stat(follow_symlinks=False)
                        size_bytes = 0 if is_dir else int(st.st_size)
                        mtime_sec = int(st.st_mtime)
                    except OSError:
                        size_bytes = 0
                        mtime_sec = 0
                    ext, kind, icon_name = classify_file(entry_path, is_dir, is_zh=self._is_zh)
                    try:
                        rel_parent = str(entry_path.parent.relative_to(root))
                        rel_hint = "" if rel_parent in ("", ".") else rel_parent.replace("\\", "/")
                    except ValueError:
                        rel_hint = ""
                    raw_ext = entry_path.suffix.lstrip(".").lower()
                    git_map = self._get_cached_git_map(root)
                    norm_key = os.path.normcase(os.path.normpath(str(entry_path)))
                    scored.append((
                        score,
                        {
                            "name": name,
                            "path": str(entry_path),
                            "is_dir": is_dir,
                            "size_bytes": size_bytes,
                            "size_display": "—" if is_dir else format_bytes(size_bytes),
                            "mtime_sec": mtime_sec,
                            "mtime_display": format_mtime(mtime_sec, now_ts, is_zh=self._is_zh),
                            "ext": ext,
                            "kind": kind,
                            "icon_name": icon_name,
                            "rel_hint": rel_hint,
                            "is_thumb_image": (not is_dir) and (raw_ext in THUMB_IMAGE_EXTS),
                            "is_archive": (not is_dir) and is_supported_archive(entry_path),
                            "is_virtual": False,
                            "inner_path": "",
                            "gitStatus": git_map.get(norm_key, "") if git_map else "",
                        },
                    ))
                if is_dir:
                    walk(entry_path, depth + 1)

        walk(root, 0)
        scored.sort(key=lambda pair: (-pair[0], not pair[1]["is_dir"], pair[1]["name"].lower()))
        return [row for _, row in scored[:80]]

    # ── Static Font, Theme, Locale & Icon Helpers ───────────────────────────

    @Property(str, constant=True)
    def uiFont(self) -> str:
        return self._ui_font

    @Property(str, constant=True)
    def monoFont(self) -> str:
        return self._mono_font

    @Property(bool, notify=themeChanged)
    def isDark(self) -> bool:
        return self._is_dark

    @Property(str, notify=themeChanged)
    def themeKey(self) -> str:
        return "dark" if self._is_dark else "light"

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

    @Property(str, notify=themeChanged)
    def bgWindow(self) -> str:
        return self._palette()["bgWindow"]

    @Property(str, notify=themeChanged)
    def bgToolbar(self) -> str:
        return self._palette()["bgToolbar"]

    @Property(str, notify=themeChanged)
    def bgSidebar(self) -> str:
        return self._palette()["bgSidebar"]

    @Property(str, notify=themeChanged)
    def bgList(self) -> str:
        return self._palette()["bgList"]

    @Property(str, notify=themeChanged)
    def bgSurface(self) -> str:
        return self._palette()["bgSurface"]

    @Property(str, notify=themeChanged)
    def bgSurfaceHover(self) -> str:
        return self._palette()["bgSurfaceHover"]

    @Property(str, notify=themeChanged)
    def bgInput(self) -> str:
        return self._palette()["bgInput"]

    @Property(str, notify=themeChanged)
    def bgCode(self) -> str:
        return self._palette()["bgCode"]

    @Property(str, notify=themeChanged)
    def bgStatusBar(self) -> str:
        return self._palette()["bgStatusBar"]

    @Property(str, notify=themeChanged)
    def bgSelected(self) -> str:
        return self._palette()["bgSelected"]

    @Property(str, notify=themeChanged)
    def bgSelectedInactive(self) -> str:
        return self._palette()["bgSelectedInactive"]

    @Property(str, notify=themeChanged)
    def border(self) -> str:
        return self._palette()["border"]

    @Property(str, notify=themeChanged)
    def borderHover(self) -> str:
        return self._palette()["borderHover"]

    @Property(str, notify=themeChanged)
    def divider(self) -> str:
        return self._palette()["divider"]

    @Property(str, notify=themeChanged)
    def subDivider(self) -> str:
        return self._palette()["subDivider"]

    @Property(str, notify=themeChanged)
    def gold(self) -> str:
        return self._palette()["gold"]

    @Property(str, notify=themeChanged)
    def goldBright(self) -> str:
        return self._palette()["goldBright"]

    @Property(str, notify=themeChanged)
    def goldText(self) -> str:
        return self._palette()["goldText"]

    @Property(str, notify=themeChanged)
    def goldFg(self) -> str:
        return self._palette()["goldFg"]

    @Property(str, notify=themeChanged)
    def goldTintBg(self) -> str:
        return self._palette()["goldTintBg"]

    @Property(str, notify=themeChanged)
    def goldTintHover(self) -> str:
        return self._palette()["goldTintHover"]

    @Property(str, notify=themeChanged)
    def goldTintBorder(self) -> str:
        return self._palette()["goldTintBorder"]

    @Property(str, notify=themeChanged)
    def selectionBg(self) -> str:
        return self._palette()["selectionBg"]

    @Property(str, notify=themeChanged)
    def selectionFg(self) -> str:
        return self._palette()["selectionFg"]

    @Property(str, notify=themeChanged)
    def textPrimary(self) -> str:
        return self._palette()["textPrimary"]

    @Property(str, notify=themeChanged)
    def textBody(self) -> str:
        return self._palette()["textBody"]

    @Property(str, notify=themeChanged)
    def textSecondary(self) -> str:
        return self._palette()["textSecondary"]

    @Property(str, notify=themeChanged)
    def textMuted(self) -> str:
        return self._palette()["textMuted"]

    @Property(str, notify=themeChanged)
    def textSelectedMeta(self) -> str:
        return self._palette()["textSelectedMeta"]

    @Property(str, notify=themeChanged)
    def statusOk(self) -> str:
        return self._palette()["statusOk"]

    @Property(str, notify=themeChanged)
    def statusOkBg(self) -> str:
        return self._palette()["statusOkBg"]

    @Property(str, notify=themeChanged)
    def statusOkBorder(self) -> str:
        return self._palette()["statusOkBorder"]

    @Property(str, notify=themeChanged)
    def statusWarn(self) -> str:
        return self._palette()["statusWarn"]

    @Property(str, notify=themeChanged)
    def statusDanger(self) -> str:
        return self._palette()["statusDanger"]

    @Property(str, notify=themeChanged)
    def statusDangerBg(self) -> str:
        return self._palette()["statusDangerBg"]

    @Property(str, notify=themeChanged)
    def statusDangerBorder(self) -> str:
        return self._palette()["statusDangerBorder"]

    @Property(str, notify=themeChanged)
    def scrollbarThumb(self) -> str:
        return self._palette()["scrollbarThumb"]

    @Property(str, notify=themeChanged)
    def trackBg(self) -> str:
        return self._palette()["trackBg"]

    @Property(str, notify=themeChanged)
    def segmentActive(self) -> str:
        return self._palette()["segmentActive"]

    @Property(str, notify=themeChanged)
    def segmentHover(self) -> str:
        return self._palette()["segmentHover"]

    @Property(str, notify=themeChanged)
    def tabActive(self) -> str:
        return self._palette()["tabActive"]

    @Property(str, notify=themeChanged)
    def tabHover(self) -> str:
        return self._palette()["tabHover"]

    @Property(str, notify=themeChanged)
    def searchBannerBg(self) -> str:
        return self._palette()["searchBannerBg"]

    @Property(str, notify=themeChanged)
    def searchBannerBorder(self) -> str:
        return self._palette()["searchBannerBorder"]

    @Property(str, notify=themeChanged)
    def activePaneBorder(self) -> str:
        return self._palette()["activePaneBorder"]

    @Property(str, notify=themeChanged)
    def inactivePaneHeader(self) -> str:
        return self._palette()["inactivePaneHeader"]

    @Property(str, notify=themeChanged)
    def sageAccent(self) -> str:
        return self._palette()["sageAccent"]

    @Property(str, notify=themeChanged)
    def dropTargetBg(self) -> str:
        return self._palette()["dropTargetBg"]

    @Property(str, notify=themeChanged)
    def gitModified(self) -> str:
        return self._palette()["gitModified"]

    @Property(str, notify=themeChanged)
    def gitAdded(self) -> str:
        return self._palette()["gitAdded"]

    # ── Async Freedesktop Thumbnail Cache API ───────────────────────────────

    @Property(int, notify=thumbUpdated)
    def thumbVersion(self) -> int:
        return self._thumb_version

    @Slot(str, result=str)
    @Slot(str, int, result=str)
    def thumbnailUrl(self, path_str: str, _version: int = 0) -> str:
        """Return cached 96x96 PNG thumbnail `file://` URL, or queue async generation."""
        if not path_str or path_str.startswith("archive://"):
            return ""
        src = Path(path_str)
        ext = src.suffix.lstrip(".").lower()
        if ext not in THUMB_IMAGE_EXTS:
            return ""
        norm_key = os.path.normcase(os.path.normpath(path_str))
        cached = self._thumb_ready.get(norm_key)
        if cached is not None:
            return cached[1]
        if norm_key in self._thumb_failed:
            return ""
        try:
            st = src.stat()
            if st.st_size <= 0 or st.st_size > THUMB_MAX_FILE_BYTES:
                self._thumb_failed.add(norm_key)
                return ""
            mtime_int = int(st.st_mtime)
        except OSError:
            return ""

        uri, cache_path = _thumbnail_cache_path(src, self._thumb_cache_dir)
        try:
            if cache_path.is_file() and int(cache_path.stat().st_mtime) >= mtime_int:
                url_str = QUrl.fromLocalFile(str(cache_path)).toString()
                self._thumb_ready[norm_key] = (mtime_int, url_str)
                return url_str
        except OSError:
            pass

        if norm_key not in self._thumb_inflight and not self._shutting_down:
            self._thumb_inflight.add(norm_key)

            def _worker(
                nk: str = norm_key,
                sp: Path = src,
                cp: Path = cache_path,
                u: str = uri,
                mt: int = mtime_int,
            ) -> None:
                ok = _generate_thumbnail_file(sp, cp, u, mt)
                url_out = QUrl.fromLocalFile(str(cp)).toString() if ok else ""
                if not self._shutting_down:
                    self._thumbReadySig.emit(nk, mt, url_out)

            try:
                self._thumb_pool.submit(_worker)
            except RuntimeError:
                self._thumb_inflight.discard(norm_key)
        return ""

    @Property(bool, notify=localeChanged)
    def isZh(self) -> bool:
        return self._is_zh

    @Property(str, notify=localeChanged)
    def langKey(self) -> str:
        return "zh" if self._is_zh else "en"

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
            self._refresh_preview()

    @Slot(str)
    def setLanguage(self, lang: str) -> None:
        new_zh = str(lang).strip().lower().startswith("zh")
        if new_zh != self._is_zh:
            self._is_zh = new_zh
            self._on_locale_updated()

    def _light_icon_url(self, name: str, src_path: Path) -> str:
        cached = self._light_icon_cache.get(name)
        if cached:
            return cached
        if self._light_icon_dir is None:
            self._light_icon_dir = Path(tempfile.mkdtemp(prefix="nuka-files-icons-"))
        out_path = self._light_icon_dir / f"{name}__light.svg"
        try:
            recolored = _recolor_svg_for_light(src_path.read_text(encoding="utf-8"))
            out_path.write_text(recolored, encoding="utf-8", newline="\n")
            url = QUrl.fromLocalFile(str(out_path)).toString()
            self._light_icon_cache[name] = url
            return url
        except OSError:
            return QUrl.fromLocalFile(str(src_path)).toString()

    @Slot(str, result=str)
    @Slot(str, str, result=str)
    def iconUrl(self, name: str, _theme_key: str = "") -> str:
        p = ICONS_DIR / f"{name}.svg"
        if not p.exists():
            p = ICONS_DIR / "file.svg"
            name = "file"
            if not p.exists():
                return ""
        if self._is_dark:
            return QUrl.fromLocalFile(str(p)).toString()
        return self._light_icon_url(name, p)

    # ── Workspace Properties ────────────────────────────────────────────────

    @Property("QVariantList", notify=workspaceChanged)
    def pinnedBookmarks(self) -> list[dict]:
        pane = self._focused_pane()
        active_cwd = "" if pane.in_archive else os.path.normpath(str(pane.cwd))
        out: list[dict] = []
        for bm in self._bookmarks:
            bm_norm = os.path.normpath(bm["path"])
            out.append({
                "label": self._tr(bm["label_key"]),
                "path": bm_norm,
                "icon": bm["icon"],
                "active": bool(active_cwd) and os.path.normcase(bm_norm) == os.path.normcase(active_cwd),
            })
        return out

    @Property("QVariantList", notify=workspaceChanged)
    def favoriteFolders(self) -> list[dict]:
        pane = self._focused_pane()
        active_cwd = "" if pane.in_archive else os.path.normpath(str(pane.cwd))
        out: list[dict] = []
        for raw_p in self._favorites:
            p = Path(raw_p)
            if not p.is_dir():
                continue
            norm = os.path.normpath(str(p.resolve()))
            label = p.name if p.name else norm
            out.append({
                "label": label,
                "path": norm,
                "active": bool(active_cwd) and os.path.normcase(norm) == os.path.normcase(active_cwd),
            })
        return out

    @Slot(str, result=bool)
    def isFavorite(self, path_str: str) -> bool:
        if not path_str or path_str.startswith("archive://"):
            return False
        try:
            norm = os.path.normpath(str(Path(path_str).resolve()))
        except OSError:
            norm = os.path.normpath(path_str)
        key = os.path.normcase(norm)
        return any(os.path.normcase(os.path.normpath(f)) == key for f in self._favorites)

    @Slot(str)
    def toggleFavorite(self, path_str: str) -> None:
        if not path_str or path_str.startswith("archive://"):
            return
        p = Path(path_str)
        if not p.is_dir():
            return
        norm = os.path.normpath(str(p.resolve()))
        key = os.path.normcase(norm)
        existing = [f for f in self._favorites if os.path.normcase(os.path.normpath(f)) == key]
        if existing:
            self._favorites = [f for f in self._favorites if os.path.normcase(os.path.normpath(f)) != key]
            self._save_favorites()
            self.workspaceChanged.emit()
            self._refresh_preview()
            self._set_notice(f"{self._tr('unfavorited_notice')}: {p.name or norm}")
        else:
            self._favorites.append(norm)
            self._save_favorites()
            self.workspaceChanged.emit()
            self._refresh_preview()
            self._set_notice(f"{self._tr('favorited_notice')}: {p.name or norm}")

    @Slot(str)
    def removeFavorite(self, path_str: str) -> None:
        if not path_str:
            return
        key = os.path.normcase(os.path.normpath(path_str))
        before = len(self._favorites)
        self._favorites = [f for f in self._favorites if os.path.normcase(os.path.normpath(f)) != key]
        if len(self._favorites) != before:
            self._save_favorites()
            self.workspaceChanged.emit()
            self._refresh_preview()
            self._set_notice(self._tr("unfavorited_notice"))

    @Slot()
    def toggleCurrentFolderFavorite(self) -> None:
        pane = self._focused_pane()
        if pane.in_archive:
            return
        self.toggleFavorite(str(pane.cwd))

    @Property("QVariantList", notify=workspaceChanged)
    def openTabs(self) -> list[dict]:
        return [
            {
                "index": idx,
                "title": tab.title,
                "cwd": str(tab.cwd),
                "active": idx == self._active_tab,
                "itemCount": len(tab.rows),
            }
            for idx, tab in enumerate(self._tabs)
        ]

    @Property(int, notify=workspaceChanged)
    def activeTabIndex(self) -> int:
        return self._active_tab

    @Property(bool, notify=workspaceChanged)
    def dualPane(self) -> bool:
        return self._dual_pane

    @Property(int, notify=workspaceChanged)
    def activePane(self) -> int:
        return self._active_pane

    @Property(bool, notify=workspaceChanged)
    def showPreview(self) -> bool:
        return self._show_preview

    @Property(bool, notify=workspaceChanged)
    def canGoBack(self) -> bool:
        return bool(self._focused_pane().history_back)

    @Property(bool, notify=workspaceChanged)
    def canGoForward(self) -> bool:
        return bool(self._focused_pane().history_forward)

    @Property("QVariantMap", notify=workspaceChanged)
    def trashInfo(self) -> dict:
        trash_dir = _get_trash_dir()
        active_pane = self._focused_pane()
        active_cwd = "" if active_pane.in_archive else str(active_pane.cwd)
        count = 0
        if trash_dir.is_dir():
            try:
                with os.scandir(trash_dir) as it:
                    for _entry in it:
                        count += 1
                        if count >= 999:
                            break
            except OSError:
                count = 0
        return {
            "label": self._tr("bm_trash"),
            "path": str(trash_dir),
            "active": bool(active_cwd) and os.path.normcase(str(trash_dir)) == os.path.normcase(active_cwd),
            "count": count,
        }

    @Property("QVariantList", notify=mountsChanged)
    def extraMounts(self) -> list[dict]:
        return self._extra_mounts

    @Property(bool, notify=workspaceChanged)
    def canGoUp(self) -> bool:
        pane = self._focused_pane()
        if pane.in_archive:
            return True
        return pane.cwd.parent != pane.cwd

    @Property("QVariantList", notify=workspaceChanged)
    def breadcrumbs(self) -> list[dict]:
        pane = self._focused_pane()
        cwd = pane.cwd
        parts = cwd.parts
        segments: list[dict] = []
        acc = Path()
        for part in parts:
            acc = Path(part) if not str(acc) or str(acc) == "." else acc / part
            clean = part.rstrip("\\/")
            if not clean:
                clean = "/"
            segments.append({
                "label": clean,
                "path": str(acc),
                "isLast": False,
            })

        if pane.in_archive and pane.archive_path is not None:
            segments.append({
                "label": pane.archive_path.name,
                "path": f"{ARCHIVE_ROOT_PREFIX}{pane.archive_path}",
                "isLast": False,
            })
            if pane.archive_inner_dir:
                acc_inner = ""
                for sub in pane.archive_inner_dir.split("/"):
                    acc_inner = f"{acc_inner}/{sub}" if acc_inner else sub
                    segments.append({
                        "label": sub,
                        "path": f"{ARCHIVE_DIR_PREFIX}{pane.archive_path}::{acc_inner}",
                        "isLast": False,
                    })

        # Keep breadcrumbs clean & readable on deeply nested paths
        if len(segments) > 5:
            segments = [segments[0], {"label": "...", "path": segments[-4]["path"], "isLast": False}] + segments[-4:]
        if segments:
            segments[-1]["isLast"] = True
        return segments

    @Property("QVariantMap", notify=workspaceChanged)
    def driveInfo(self) -> dict:
        return self._drive_info

    # ── Left (Primary) Pane Properties ──────────────────────────────────────

    @Property("QVariantList", notify=workspaceChanged)
    def leftPaneRows(self) -> list[dict]:
        rows = (
            self._search_rows
            if (self._search_query.strip() and self._active_pane == 0)
            else self._current_left_pane().rows
        )
        return self._apply_picker_filter(rows)

    @staticmethod
    def _parse_picker_filters(raw: str) -> list[str]:
        if not raw:
            return []
        try:
            parsed = json.loads(raw)
            pats: list[str] = []
            if isinstance(parsed, list):
                for item in parsed:
                    if isinstance(item, dict):
                        for p in item.get("patterns") or []:
                            if isinstance(p, str) and p.strip():
                                pats.append(p.strip())
                    elif isinstance(item, str) and item.strip():
                        pats.append(item.strip())
            return pats
        except json.JSONDecodeError:
            return [tok.strip() for tok in re.split(r"[;,]", raw) if tok.strip()]

    @staticmethod
    def _format_picker_filter_label(raw: str, patterns: list[str]) -> str:
        if not patterns:
            return ""
        try:
            parsed = json.loads(raw)
            if isinstance(parsed, list) and parsed and isinstance(parsed[0], dict) and parsed[0].get("name"):
                return f"{parsed[0]['name']} ({', '.join(patterns[:4])})"
        except json.JSONDecodeError:
            pass
        return ", ".join(patterns[:4])

    def _apply_picker_filter(self, rows: list[dict]) -> list[dict]:
        if not self._picker_mode or not self._picker_filter_patterns:
            return rows
        if any(p in ("*", "*.*") for p in self._picker_filter_patterns):
            return rows
        filtered: list[dict] = []
        for row in rows:
            if row.get("is_dir"):
                filtered.append(row)
                continue
            name = str(row.get("name") or "")
            if any(
                fnmatch.fnmatch(name.lower(), pat.lower())
                for pat in self._picker_filter_patterns
                if "/" not in pat
            ):
                filtered.append(row)
        return filtered

    @Property(str, notify=pickerChanged)
    def pickerMode(self) -> str:
        return self._picker_mode

    @Property(bool, notify=pickerChanged)
    def isPickerMode(self) -> bool:
        return bool(self._picker_mode)

    @Property(str, notify=pickerChanged)
    def pickerTitle(self) -> str:
        if self._picker_title:
            return self._picker_title
        titles = {
            "open-file": ("Open File", "打开文件"),
            "open-files": ("Open Files", "选择多个文件"),
            "open-dir": ("Select Folder", "选择文件夹"),
            "save-file": ("Save File", "保存文件"),
        }
        en, zh = titles.get(self._picker_mode, ("Files", "文件"))
        return zh if self._is_zh else en

    @Property(str, notify=pickerChanged)
    def pickerSaveName(self) -> str:
        return self._picker_save_name

    @Slot(str)
    def setPickerSaveName(self, name: str) -> None:
        self._picker_save_name = name
        self.pickerChanged.emit()

    @Property(str, notify=pickerChanged)
    def pickerFilterLabel(self) -> str:
        return self._picker_filter_label

    @Property(int, notify=pickerChanged)
    def pickerSelectedCount(self) -> int:
        if self._picker_mode == "open-files":
            return len(self._picker_selected_paths)
        pane = self._focused_pane()
        if self._picker_mode == "open-dir":
            return 1
        return 1 if pane.selected_path else 0

    @Slot(str)
    def togglePickerPath(self, path_str: str) -> None:
        if self._picker_mode != "open-files" or not path_str:
            return
        if path_str in self._picker_selected_paths:
            self._picker_selected_paths.remove(path_str)
        else:
            self._picker_selected_paths.append(path_str)
        self.pickerChanged.emit()

    @Slot(str, result=bool)
    def isPickerPathSelected(self, path_str: str) -> bool:
        return path_str in self._picker_selected_paths

    def _emit_picker_json(self, cancelled: bool, paths: list[str]) -> None:
        if self._picker_result_emitted:
            return
        self._picker_result_emitted = True
        uris = [Path(p).resolve().as_uri() for p in paths]
        payload = {"cancelled": cancelled, "uris": uris, "paths": paths}
        print(json.dumps(payload, ensure_ascii=False), flush=True)
        self._picker_exit_code = 1 if cancelled else 0
        app = QGuiApplication.instance()
        if app is not None:
            app.quit()

    @Slot(str)
    def confirmPickerSelection(self, save_name: str = "") -> None:
        if not self._picker_mode:
            return
        pane = self._focused_pane()
        if self._picker_mode == "open-dir":
            chosen = pane.selected_path if (pane.selected_path and Path(pane.selected_path).is_dir()) else str(pane.cwd)
            self._emit_picker_json(False, [chosen])
        elif self._picker_mode == "save-file":
            fname = (save_name or self._picker_save_name or self._picker_suggested_name).strip()
            if not fname:
                self._set_notice("Enter a filename" if not self._is_zh else "请输入文件名")
                return
            if "/" in fname or "\\" in fname or fname in (".", ".."):
                self._set_notice("Invalid filename" if not self._is_zh else "无效文件名")
                return
            self._emit_picker_json(False, [str(pane.cwd / fname)])
        elif self._picker_mode == "open-files":
            chosen_list = list(self._picker_selected_paths)
            if not chosen_list and pane.selected_path and Path(pane.selected_path).is_file():
                chosen_list = [pane.selected_path]
            if not chosen_list:
                self._set_notice("Select at least one file" if not self._is_zh else "请至少选择一个文件")
                return
            self._emit_picker_json(False, chosen_list)
        else:
            if not pane.selected_path or not Path(pane.selected_path).is_file():
                self._set_notice("Select a file" if not self._is_zh else "请选择一个文件")
                return
            self._emit_picker_json(False, [pane.selected_path])

    @Slot()
    def cancelPicker(self) -> None:
        if self._picker_mode:
            self._emit_picker_json(True, [])

    @Slot(str)
    def mountNetworkLocation(self, uri: str) -> None:
        """Mount SMB/SFTP/MTP network URI via GVFS (`gio mount`) and refresh mounts."""
        cleaned = uri.strip()
        if not cleaned or os.name != "posix" or not shutil.which("gio"):
            return
        try:
            proc = subprocess.run(["gio", "mount", cleaned], capture_output=True, text=True, timeout=10, check=False)
            if proc.returncode == 0:
                self._set_notice(f"Mounted {cleaned}" if not self._is_zh else f"已挂载 {cleaned}")
                self.refreshMounts()
            else:
                err = (proc.stderr or proc.stdout or "mount failed").strip()
                self._set_notice(err[:80])
        except (OSError, subprocess.SubprocessError) as exc:
            self._set_notice(str(exc)[:80])

    @Property(str, notify=workspaceChanged)
    def leftPaneTitle(self) -> str:
        return self._current_left_pane().title

    @Property(str, notify=workspaceChanged)
    def leftPanePathShort(self) -> str:
        pane = self._current_left_pane()
        if pane.in_archive and pane.archive_path is not None:
            if pane.archive_inner_dir:
                return f"{pane.archive_path.name} / {pane.archive_inner_dir}"
            return pane.archive_path.name
        cwd = pane.cwd
        parts = [p.rstrip("\\/") for p in cwd.parts if p.rstrip("\\/")]
        return " / ".join(parts[-2:]) if len(parts) >= 2 else str(cwd)

    @Property(str, notify=workspaceChanged)
    def leftPaneCwd(self) -> str:
        return str(self._current_left_pane().cwd)

    @Property(bool, notify=workspaceChanged)
    def leftPaneIsArchive(self) -> bool:
        return self._current_left_pane().in_archive

    @Property(str, notify=workspaceChanged)
    def leftPaneArchivePath(self) -> str:
        ap = self._current_left_pane().archive_path
        return str(ap) if ap is not None else ""

    @Property(str, notify=workspaceChanged)
    def leftPaneArchiveName(self) -> str:
        ap = self._current_left_pane().archive_path
        return ap.name if ap is not None else ""

    @Property(int, notify=workspaceChanged)
    def leftPaneArchiveTotalCount(self) -> int:
        return len(self._current_left_pane().archive_entries)

    @Property(str, notify=workspaceChanged)
    def leftPaneSelectedPath(self) -> str:
        return self._current_left_pane().selected_path

    @Property(str, notify=workspaceChanged)
    def leftPaneSortKey(self) -> str:
        return self._current_left_pane().sort_key

    @Property(bool, notify=workspaceChanged)
    def leftPaneSortAsc(self) -> bool:
        return self._current_left_pane().sort_asc

    @Property(int, notify=workspaceChanged)
    def leftPaneItemCount(self) -> int:
        return len(self.leftPaneRows)

    # ── Right (Secondary Split) Pane Properties ─────────────────────────────

    @Property("QVariantList", notify=workspaceChanged)
    def rightPaneRows(self) -> list[dict]:
        if self._search_query.strip() and self._active_pane == 1:
            return self._search_rows
        return self._right_pane.rows

    @Property(str, notify=workspaceChanged)
    def rightPaneTitle(self) -> str:
        return self._right_pane.title

    @Property(str, notify=workspaceChanged)
    def rightPanePathShort(self) -> str:
        pane = self._right_pane
        if pane.in_archive and pane.archive_path is not None:
            if pane.archive_inner_dir:
                return f"{pane.archive_path.name} / {pane.archive_inner_dir}"
            return pane.archive_path.name
        cwd = pane.cwd
        parts = [p.rstrip("\\/") for p in cwd.parts if p.rstrip("\\/")]
        return " / ".join(parts[-2:]) if len(parts) >= 2 else str(cwd)

    @Property(str, notify=workspaceChanged)
    def rightPaneCwd(self) -> str:
        return str(self._right_pane.cwd)

    @Property(bool, notify=workspaceChanged)
    def rightPaneIsArchive(self) -> bool:
        return self._right_pane.in_archive

    @Property(str, notify=workspaceChanged)
    def rightPaneArchivePath(self) -> str:
        ap = self._right_pane.archive_path
        return str(ap) if ap is not None else ""

    @Property(str, notify=workspaceChanged)
    def rightPaneArchiveName(self) -> str:
        ap = self._right_pane.archive_path
        return ap.name if ap is not None else ""

    @Property(int, notify=workspaceChanged)
    def rightPaneArchiveTotalCount(self) -> int:
        return len(self._right_pane.archive_entries)

    @Property(str, notify=workspaceChanged)
    def rightPaneSelectedPath(self) -> str:
        return self._right_pane.selected_path

    @Property(str, notify=workspaceChanged)
    def rightPaneSortKey(self) -> str:
        return self._right_pane.sort_key

    @Property(bool, notify=workspaceChanged)
    def rightPaneSortAsc(self) -> bool:
        return self._right_pane.sort_asc

    @Property(int, notify=workspaceChanged)
    def rightPaneItemCount(self) -> int:
        return len(self.rightPaneRows)

    # ── Search, Preview & Status Properties ─────────────────────────────────

    @Property(str, notify=searchChanged)
    def searchQuery(self) -> str:
        return self._search_query

    @Property(bool, notify=searchChanged)
    def searchActive(self) -> bool:
        return bool(self._search_query.strip())

    @Property(str, notify=searchChanged)
    def searchEngineLabel(self) -> str:
        return self._search_engine_label

    @Property("QVariantMap", notify=previewChanged)
    def preview(self) -> dict:
        return self._preview

    @Property(str, notify=statusChanged)
    def statusLeftText(self) -> str:
        pane = self._focused_pane()
        rows = self._search_rows if self._search_query.strip() else pane.rows
        total = len(rows)
        sel_row = next((r for r in rows if r["path"] == pane.selected_path), None)
        if self._is_zh:
            if sel_row is None:
                return f"{total} 项"
            if sel_row["is_dir"]:
                return f"{total} 项  ·  已选 1 项 (文件夹)"
            return f"{total} 项  ·  已选 1 项 ({sel_row['size_display']})"
        item_word = "item" if total == 1 else "items"
        if sel_row is None:
            return f"{total} {item_word}"
        if sel_row["is_dir"]:
            return f"{total} {item_word}  ·  1 selected (Folder)"
        return f"{total} {item_word}  ·  1 selected ({sel_row['size_display']})"

    @Property(str, notify=statusChanged)
    def statusNotice(self) -> str:
        return self._status_notice

    @Property(str, notify=localeChanged)
    def statusBackendText(self) -> str:
        return self._tr("backend_ready")

    # ── Interactive Slots ───────────────────────────────────────────────────

    @Slot(str)
    def setSearchQuery(self, query: str) -> None:
        if query == self._search_query:
            return
        self._search_query = query
        self._run_search(query)
        self.statusChanged.emit()

    @Slot()
    def clearSearch(self) -> None:
        if not self._search_query:
            return
        self._search_query = ""
        self._search_rows = []
        self.searchChanged.emit()
        self.workspaceChanged.emit()
        self._refresh_preview()
        self.statusChanged.emit()

    @Slot(int)
    def setActivePane(self, pane_index: int) -> None:
        target = 1 if (pane_index == 1 and self._dual_pane) else 0
        if target == self._active_pane:
            return
        self._active_pane = target
        if self._search_query.strip():
            self._run_search(self._search_query)
        self.workspaceChanged.emit()
        self._refresh_preview()
        self.statusChanged.emit()

    @Slot(bool)
    def setDualPane(self, enabled: bool) -> None:
        if enabled == self._dual_pane:
            return
        self._dual_pane = enabled
        if not enabled:
            self._active_pane = 0
        self.workspaceChanged.emit()
        self._refresh_preview()
        self.statusChanged.emit()
        self._schedule_git_for_visible_panes()

    @Slot(bool)
    def setShowPreview(self, enabled: bool) -> None:
        if enabled == self._show_preview:
            return
        self._show_preview = enabled
        self.workspaceChanged.emit()

    @Slot()
    def togglePreview(self) -> None:
        self.setShowPreview(not self._show_preview)

    @Slot(str)
    def navigateTo(self, path_str: str) -> None:
        pane = self._focused_pane()
        # Support clicking virtual archive breadcrumb segments
        if path_str.startswith(ARCHIVE_ROOT_PREFIX):
            arch_p = Path(path_str[len(ARCHIVE_ROOT_PREFIX) :])
            if pane.in_archive and pane.archive_path == arch_p.resolve():
                ok = pane.navigate_archive_dir("", is_zh=self._is_zh)
            else:
                ok = pane.open_archive(arch_p, is_zh=self._is_zh)
            if ok:
                self.workspaceChanged.emit()
                self._refresh_preview()
                self.statusChanged.emit()
            return
        if path_str.startswith(ARCHIVE_DIR_PREFIX):
            payload = path_str[len(ARCHIVE_DIR_PREFIX) :]
            if "::" in payload:
                arch_s, inner_d = payload.split("::", 1)
                arch_p = Path(arch_s)
                if not pane.in_archive or pane.archive_path != arch_p.resolve():
                    pane.open_archive(arch_p, is_zh=self._is_zh)
                if pane.navigate_archive_dir(inner_d, is_zh=self._is_zh):
                    self.workspaceChanged.emit()
                    self._refresh_preview()
                    self.statusChanged.emit()
            return

        target_p = Path(path_str)
        if not target_p.exists():
            # Create standard XDG user folders (Desktop / Documents / Downloads) on first click
            norm_target = os.path.normcase(os.path.normpath(path_str))
            if any(
                bm.get("auto_create") and os.path.normcase(os.path.normpath(bm["path"])) == norm_target
                for bm in self._bookmarks
            ):
                try:
                    target_p.mkdir(parents=True, exist_ok=True)
                except OSError:
                    pass
        git_map = self._get_cached_git_map(target_p)
        if pane.navigate(target_p, is_zh=self._is_zh, git_map=git_map):
            if self._search_query:
                self._search_query = ""
                self._search_rows = []
                self.searchChanged.emit()
            self._drive_info = _detect_drive_info(pane.cwd)
            self.workspaceChanged.emit()
            self._refresh_preview()
            self.statusChanged.emit()
            self._schedule_git_for_dir(pane.cwd)

    @Slot(int, str)
    def navigatePaneTo(self, pane_index: int, path_str: str) -> None:
        if pane_index == 1 and self._dual_pane:
            self._active_pane = 1
        else:
            self._active_pane = 0
        self.navigateTo(path_str)

    @Slot()
    def goBack(self) -> None:
        pane = self._focused_pane()
        if pane.go_back(is_zh=self._is_zh, git_map=self._get_cached_git_map(pane.cwd)):
            self.clearSearch()
            self.workspaceChanged.emit()
            self._refresh_preview()
            self.statusChanged.emit()
            self._schedule_git_for_visible_panes()

    @Slot()
    def goForward(self) -> None:
        pane = self._focused_pane()
        if pane.go_forward(is_zh=self._is_zh, git_map=self._get_cached_git_map(pane.cwd)):
            self.clearSearch()
            self.workspaceChanged.emit()
            self._refresh_preview()
            self.statusChanged.emit()
            self._schedule_git_for_visible_panes()

    @Slot()
    def goUp(self) -> None:
        pane = self._focused_pane()
        if pane.go_up(is_zh=self._is_zh, git_map=self._get_cached_git_map(pane.cwd)):
            self.clearSearch()
            self.workspaceChanged.emit()
            self._refresh_preview()
            self.statusChanged.emit()
            self._schedule_git_for_visible_panes()

    @Slot()
    def refresh(self) -> None:
        self._thumb_failed.clear()
        self._git_cache.clear()
        self._current_left_pane().reload(is_zh=self._is_zh)
        self._right_pane.reload(is_zh=self._is_zh)
        self._drive_info = _detect_drive_info(self._focused_pane().cwd)
        if self._search_query.strip():
            self._run_search(self._search_query)
        self.workspaceChanged.emit()
        self._refresh_preview()
        self.statusChanged.emit()
        self._schedule_git_for_visible_panes(force=True)
        if os.name == "posix":
            self.refreshMounts()

    @Slot(int, str)
    def selectRow(self, pane_index: int, path_str: str) -> None:
        self._active_pane = 1 if (pane_index == 1 and self._dual_pane) else 0
        pane = self._pane_by_index(self._active_pane)
        pane.selected_path = path_str
        if self._picker_mode == "save-file" and path_str and Path(path_str).is_file():
            self._picker_save_name = Path(path_str).name
            self.pickerChanged.emit()
        elif self._picker_mode == "open-files" and path_str and Path(path_str).is_file():
            self.togglePickerPath(path_str)
        elif self._picker_mode:
            self.pickerChanged.emit()
        self.workspaceChanged.emit()
        self._refresh_preview()
        self.statusChanged.emit()

    @Slot(int, str)
    def activateRow(self, pane_index: int, path_str: str) -> None:
        self._active_pane = 1 if (pane_index == 1 and self._dual_pane) else 0
        pane = self._pane_by_index(self._active_pane)

        # Virtual archive navigation
        if pane.in_archive or path_str.startswith("archive://"):
            row = next((r for r in pane.rows if r["path"] == path_str), None)
            if row is not None and row.get("is_dir"):
                if pane.navigate_archive_dir(str(row.get("inner_path") or ""), is_zh=self._is_zh):
                    self.workspaceChanged.emit()
                    self._refresh_preview()
                    self.statusChanged.emit()
                return
            self.selectRow(pane_index, path_str)
            return

        p = Path(path_str)
        if p.is_dir():
            self.navigatePaneTo(pane_index, str(p))
            return

        if self._picker_mode:
            if self._picker_mode == "open-file" and p.is_file():
                pane.selected_path = str(p)
                self.confirmPickerSelection("")
            elif self._picker_mode == "save-file" and p.is_file():
                self._picker_save_name = p.name
                self.pickerChanged.emit()
                self.confirmPickerSelection(p.name)
            elif self._picker_mode == "open-files" and p.is_file():
                self.selectRow(pane_index, str(p))
            return

        if p.is_file() and is_supported_archive(p):
            self.openArchive(pane_index, str(p))
        elif p.is_file() and p.suffix.lstrip(".").lower() in {
            "mp4", "mkv", "webm", "mov", "avi", "flv", "ts", "m2ts", "m4v",
            "mp3", "flac", "ogg", "opus", "wav", "m4a", "aac", "m3u", "m3u8", "pls",
        }:
            self.selectRow(pane_index, str(p))
            player_bin = shutil.which("nuka-player-gui")
            if player_bin:
                try:
                    kwargs: dict = {"stdout": subprocess.DEVNULL, "stderr": subprocess.DEVNULL}
                    if os.name == "posix":
                        kwargs["start_new_session"] = True
                    subprocess.Popen([player_bin, str(p)], **kwargs)
                except OSError:
                    pass
        elif p.is_file() and os.name == "posix" and shutil.which("xdg-open"):
            self.selectRow(pane_index, str(p))
            try:
                subprocess.Popen(
                    ["xdg-open", str(p)],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    start_new_session=True,
                )
            except OSError:
                pass
        else:
            self.selectRow(pane_index, str(p))
            if not self._show_preview:
                self.setShowPreview(True)

    @Slot(int, str)
    def toggleSort(self, pane_index: int, column_key: str) -> None:
        pane = self._pane_by_index(pane_index)
        if pane.sort_key == column_key:
            pane.sort_asc = not pane.sort_asc
        else:
            pane.sort_key = column_key
            pane.sort_asc = column_key in ("name", "kind")
        pane.rows = sort_rows(pane.rows, pane.sort_key, pane.sort_asc)
        self.workspaceChanged.emit()

    @Slot(str)
    def addTab(self, path_str: str = "") -> None:
        target = Path(path_str).resolve() if path_str else self._current_left_pane().cwd
        if not target.is_dir():
            target = self._current_left_pane().cwd
        tab = PaneState(cwd=target)
        tab.reload(is_zh=self._is_zh, git_map=self._get_cached_git_map(target))
        self._tabs.append(tab)
        self._active_tab = len(self._tabs) - 1
        self._active_pane = 0
        self.workspaceChanged.emit()
        self._refresh_preview()
        self.statusChanged.emit()
        self._schedule_git_for_dir(target)

    @Slot(int)
    def switchTab(self, index: int) -> None:
        if 0 <= index < len(self._tabs):
            self._active_tab = index
            self._active_pane = 0
            self.clearSearch()
            self.workspaceChanged.emit()
            self._refresh_preview()
            self.statusChanged.emit()
            self._schedule_git_for_visible_panes()

    @Slot(int)
    def closeTab(self, index: int) -> None:
        if len(self._tabs) <= 1 or not (0 <= index < len(self._tabs)):
            return
        self._tabs.pop(index)
        self._active_tab = min(self._active_tab, len(self._tabs) - 1)
        self._active_pane = 0
        self.workspaceChanged.emit()
        self._refresh_preview()
        self.statusChanged.emit()

    # ── Removable Drives & Remote Mounts Slots ──────────────────────────────

    @Slot()
    def refreshMounts(self) -> None:
        if self._shutting_down or self._mounts_inflight or os.name != "posix":
            return
        self._mounts_inflight = True
        is_zh = self._is_zh

        def _worker() -> None:
            result = _discover_extra_mounts(is_zh=is_zh)
            if not self._shutting_down:
                self._mountsReadySig.emit(result)

        try:
            self._io_pool.submit(_worker)
        except RuntimeError:
            self._mounts_inflight = False

    @Slot(str)
    def unmountDrive(self, mount_path: str) -> None:
        entry = next((m for m in self._extra_mounts if m.get("mountPath") == mount_path), None)
        if entry is None:
            return
        label = str(entry.get("label") or Path(mount_path).name or mount_path)
        mp_norm = os.path.normcase(os.path.normpath(mount_path))

        # Step out of the mountpoint in any pane currently browsing inside it
        home_p = Path.home().resolve()
        navigated_out = False
        for pane in (*self._tabs, self._right_pane):
            cwd_norm = os.path.normcase(os.path.normpath(str(pane.cwd)))
            if cwd_norm == mp_norm or cwd_norm.startswith(mp_norm + os.sep):
                pane.navigate(home_p, is_zh=self._is_zh, git_map=self._get_cached_git_map(home_p))
                navigated_out = True
        if navigated_out:
            self.workspaceChanged.emit()
            self._refresh_preview()

        ejected_lbl = self._tr("ejected")
        failed_lbl = self._tr("eject_failed")
        is_zh = self._is_zh

        def _worker(ent: dict = dict(entry), lbl: str = label) -> None:
            ok, err = _unmount_drive_sync(ent)
            if not self._shutting_down:
                msg = f"{ejected_lbl} · {lbl}" if ok else f"{failed_lbl}: {err}"
                self._bgOpDoneSig.emit(ok, msg, "")
                # Trigger fresh mount discovery
                mounts = _discover_extra_mounts(is_zh=is_zh)
                if not self._shutting_down:
                    self._mountsReadySig.emit(mounts)

        try:
            self._io_pool.submit(_worker)
        except RuntimeError:
            pass

    # ── Trash & Drag-and-Drop Slots ─────────────────────────────────────────

    @Slot()
    def navigateTrash(self) -> None:
        trash_dir = _get_trash_dir()
        try:
            trash_dir.mkdir(parents=True, exist_ok=True)
        except OSError:
            pass
        if trash_dir.is_dir():
            self.navigateTo(str(trash_dir))

    @Slot(str)
    def moveToTrash(self, path_str: str) -> None:
        if not path_str or path_str.startswith("archive://"):
            return
        src = Path(path_str)
        if not src.exists():
            return
        ok, err = _move_to_trash_sync(src)
        if ok:
            self._git_cache.clear()
            self._reload_all_panes()
            self.workspaceChanged.emit()
            self._refresh_preview()
            self.statusChanged.emit()
            self._set_notice(f"{self._tr('trashed')} · {src.name}")
            self._schedule_git_for_visible_panes(force=True)
        else:
            self._set_notice(f"{self._tr('trash_failed')}: {err}")

    @Slot(str, str, bool, result=bool)
    def canDrop(self, source_path: str, target_dir: str, copy_mode: bool) -> bool:
        if not source_path or source_path.startswith("archive://") or not target_dir:
            return False
        src = Path(source_path)
        if not src.exists():
            return False
        if target_dir == TRASH_TARGET_SENTINEL:
            trash_resolved = _get_trash_dir().resolve()
            src_resolved = src.resolve()
            return src_resolved != trash_resolved and src_resolved.parent != trash_resolved

        dst_dir = Path(target_dir)
        if not dst_dir.is_dir():
            return False
        try:
            src_r = src.resolve()
            dst_r = dst_dir.resolve()
        except OSError:
            return False
        if src_r == dst_r:
            return False
        if src_r.is_dir() and src_r in dst_r.parents:
            return False
        if (not copy_mode) and src_r.parent == dst_r:
            return False
        return True

    @Slot(str, str, bool)
    def handleDrop(self, source_path: str, target_dir: str, copy_mode: bool) -> None:
        if not self.canDrop(source_path, target_dir, copy_mode):
            return
        if target_dir == TRASH_TARGET_SENTINEL:
            self.moveToTrash(source_path)
            return

        src = Path(source_path).resolve()
        dst_dir = Path(target_dir).resolve()
        dst = _unique_dest_path(dst_dir, src.name)
        nuka_bin = self._nuka_files_bin
        verb_ok = self._tr("copied_to") if copy_mode else self._tr("moved_to")
        verb_fail = self._tr("drop_failed")

        def _worker() -> None:
            try:
                if copy_mode:
                    _copy_entry_sync(src, dst, nuka_files_bin=nuka_bin)
                else:
                    shutil.move(str(src), str(dst))
                msg = f"{verb_ok} {src.name} → {dst_dir.name or str(dst_dir)}"
                if not self._shutting_down:
                    self._bgOpDoneSig.emit(True, msg, str(dst))
            except OSError as exc:
                if not self._shutting_down:
                    self._bgOpDoneSig.emit(False, f"{verb_fail}: {exc}", "")

        try:
            self._io_pool.submit(_worker)
        except RuntimeError:
            pass

    @Slot("QVariantList", str, bool)
    def handleExternalDrop(self, urls: list, target_dir: str, copy_mode: bool) -> None:
        if not urls or not target_dir:
            return
        for raw in urls:
            qurl = raw if isinstance(raw, QUrl) else QUrl(str(raw))
            local = qurl.toLocalFile() if qurl.isLocalFile() else str(raw)
            if local and self.canDrop(local, target_dir, copy_mode):
                self.handleDrop(local, target_dir, copy_mode)

    # ── Archive Browse, Extract & Compress Slots ────────────────────────────

    @Slot(int, str)
    def openArchive(self, pane_index: int, path_str: str) -> None:
        self._active_pane = 1 if (pane_index == 1 and self._dual_pane) else 0
        pane = self._pane_by_index(self._active_pane)
        arch = Path(path_str)
        if pane.open_archive(arch, is_zh=self._is_zh):
            if self._search_query:
                self._search_query = ""
                self._search_rows = []
                self.searchChanged.emit()
            self.workspaceChanged.emit()
            self._refresh_preview()
            self.statusChanged.emit()

    @Slot(int)
    def exitArchive(self, pane_index: int) -> None:
        pane = self._pane_by_index(pane_index)
        if pane.exit_archive(is_zh=self._is_zh, git_map=self._get_cached_git_map(pane.cwd)):
            self.workspaceChanged.emit()
            self._refresh_preview()
            self.statusChanged.emit()
            self._schedule_git_for_dir(pane.cwd)

    @Slot(str, bool)
    def extractArchive(self, archive_path_str: str, to_folder: bool) -> None:
        arch = Path(archive_path_str)
        if not arch.is_file() or not is_supported_archive(arch):
            return
        if to_folder:
            stem = archive_base_stem(arch)
            dest_dir = _unique_dest_path(arch.parent, stem)
        else:
            dest_dir = arch.parent

        self._set_notice(f"{self._tr('extracting')} · {arch.name}")
        extracted_lbl = self._tr("extracted_to")
        failed_lbl = self._tr("extract_failed")
        zstd_lbl = self._tr("zstd_missing")

        def _worker() -> None:
            try:
                _extract_archive_sync(arch, dest_dir)
                target_name = dest_dir.name or str(dest_dir)
                if not self._shutting_down:
                    self._bgOpDoneSig.emit(True, f"{extracted_lbl} · {target_name}", str(dest_dir) if to_folder else "")
            except Exception as exc:  # noqa: BLE001
                err_txt = zstd_lbl if str(exc) == "zstd" else str(exc)
                if not self._shutting_down:
                    self._bgOpDoneSig.emit(False, f"{failed_lbl}: {err_txt}", "")

        try:
            self._io_pool.submit(_worker)
        except RuntimeError:
            pass

    @Slot(str, str)
    def compressPath(self, target_path_str: str, fmt: str) -> None:
        if not target_path_str or target_path_str.startswith("archive://"):
            return
        src = Path(target_path_str)
        if not src.exists():
            return
        norm_fmt = "tar.zst" if fmt == "tar.zst" else "zip"
        self._set_notice(f"{self._tr('compressing')} · {src.name}")
        created_lbl = self._tr("compressed")
        failed_lbl = self._tr("compress_failed")
        zstd_lbl = self._tr("zstd_missing")

        def _worker() -> None:
            try:
                out_path = _compress_path_sync(src, norm_fmt)
                if not self._shutting_down:
                    self._bgOpDoneSig.emit(True, f"{created_lbl} · {out_path.name}", str(out_path))
            except Exception as exc:  # noqa: BLE001
                err_txt = zstd_lbl if str(exc) == "zstd_missing" else str(exc)
                if not self._shutting_down:
                    self._bgOpDoneSig.emit(False, f"{failed_lbl}: {err_txt}", "")

        try:
            self._io_pool.submit(_worker)
        except RuntimeError:
            pass

    @Slot()
    def openQuickLook(self) -> None:
        """Spawn floating `nuka-quicklook` preview window for the active pane's selected item."""
        pane = self._focused_pane()
        target = pane.selected_path
        if pane.in_archive or not target or target.startswith("archive://") or not Path(target).exists():
            return

        cmd: list[str] | None = None
        on_path = shutil.which("nuka-quicklook")
        if on_path:
            cmd = [on_path, target]
        else:
            for candidate in (
                SCRIPT_DIR.parent / "nuka-quicklook" / "nuka-quicklook.py",
                Path("/usr/lib/nuka/nuka-quicklook/nuka-quicklook.py"),
            ):
                if candidate.is_file():
                    cmd = [sys.executable, str(candidate), target]
                    break
        if not cmd:
            return

        if self._theme_override in ("dark", "light"):
            cmd += ["--theme", self._theme_override]
        if self._lang_override:
            cmd += ["--lang", self._lang_override]

        try:
            kwargs: dict = {"stdout": subprocess.DEVNULL, "stderr": subprocess.DEVNULL}
            if os.name == "posix":
                kwargs["start_new_session"] = True
            subprocess.Popen(cmd, **kwargs)
        except OSError:
            pass

    @Property(bool, notify=workspaceChanged)
    def showHidden(self) -> bool:
        return self._show_hidden

    @Slot()
    def toggleHiddenFiles(self) -> None:
        self._show_hidden = not self._show_hidden
        for tab in self._tabs:
            tab.show_hidden = self._show_hidden
            tab.reload(is_zh=self._is_zh, git_map=self._get_cached_git_map(tab.cwd))
        self._right_pane.show_hidden = self._show_hidden
        self._right_pane.reload(is_zh=self._is_zh, git_map=self._get_cached_git_map(self._right_pane.cwd))
        self.workspaceChanged.emit()
        self._refresh_preview()
        msg = (
            ("显示隐藏文件" if self._show_hidden else "隐藏点文件")
            if self._is_zh
            else ("Showing hidden files" if self._show_hidden else "Hiding dotfiles")
        )
        self._set_notice(msg)

    @Slot(str)
    def createNewFolder(self, name: str = "") -> None:
        pane = self._focused_pane()
        if pane.in_archive:
            return
        folder_name = name.strip()
        if not folder_name:
            base = "新建文件夹" if self._is_zh else "New Folder"
            cand = pane.cwd / base
            idx = 2
            while cand.exists():
                cand = pane.cwd / f"{base} {idx}"
                idx += 1
            folder_name = cand.name
        if "/" in folder_name or "\\" in folder_name or folder_name in (".", ".."):
            return
        try:
            target = pane.cwd / folder_name
            if self._nuka_files_bin:
                proc = subprocess.run(
                    [self._nuka_files_bin, "mkdir", str(pane.cwd), folder_name],
                    capture_output=True, text=True, timeout=3.0, check=False, creationflags=_SUBPROC_FLAGS,
                )
                if proc.returncode != 0 and not target.exists():
                    target.mkdir(parents=False, exist_ok=False)
            else:
                target.mkdir(parents=False, exist_ok=False)
            self._git_cache.clear()
            pane.reload(is_zh=self._is_zh)
            pane.selected_path = str(target)
            self.workspaceChanged.emit()
            self._refresh_preview()
            self._set_notice((f"已创建文件夹 · {folder_name}" if self._is_zh else f"Created folder · {folder_name}"))
        except OSError as exc:
            self._set_notice(f"mkdir failed: {exc}")

    @Slot(str)
    def renameSelected(self, new_name: str) -> None:
        pane = self._focused_pane()
        if pane.in_archive or not pane.selected_path or not new_name.strip():
            return
        src = Path(pane.selected_path)
        clean = new_name.strip()
        if "/" in clean or "\\" in clean or clean in (".", ".."):
            return
        dst = src.parent / clean
        if dst == src or dst.exists():
            return
        try:
            if self._nuka_files_bin:
                proc = subprocess.run(
                    [self._nuka_files_bin, "rename", str(src), clean],
                    capture_output=True, text=True, timeout=3.0, check=False, creationflags=_SUBPROC_FLAGS,
                )
                if proc.returncode != 0 and not dst.exists():
                    src.rename(dst)
            else:
                src.rename(dst)
            self._git_cache.clear()
            pane.reload(is_zh=self._is_zh)
            pane.selected_path = str(dst)
            self.workspaceChanged.emit()
            self._refresh_preview()
            self._set_notice(f"Renamed -> {clean}" if not self._is_zh else f"已重命名为 {clean}")
        except OSError as exc:
            self._set_notice(f"Rename failed: {exc}")

    @Slot()
    def openTerminalHere(self) -> None:
        cwd = str(self._focused_pane().cwd)
        term = shutil.which("ghostty") or shutil.which("kitty") or shutil.which("alacritty")
        if not term:
            self._set_notice("Terminal not found" if not self._is_zh else "未找到终端程序")
            return
        cmd = [term, f"--working-directory={cwd}"] if Path(term).name == "ghostty" else [term]
        try:
            kwargs: dict = {"cwd": cwd, "stdout": subprocess.DEVNULL, "stderr": subprocess.DEVNULL}
            if os.name == "posix":
                kwargs["start_new_session"] = True
            subprocess.Popen(cmd, **kwargs)
        except OSError:
            pass

    @Slot()
    def toggleExecutableBit(self) -> None:
        pane = self._focused_pane()
        if pane.in_archive or not pane.selected_path:
            return
        p = Path(pane.selected_path)
        if not p.is_file():
            return
        try:
            if os.name == "posix":
                cur_mode = os.stat(p).st_mode
                is_exec = bool(cur_mode & 0o111)
                new_mode = (cur_mode & ~0o111) if is_exec else (cur_mode | 0o111)
                os.chmod(p, new_mode)
                self._refresh_preview()
                self._set_notice(
                    ("已移除可执行权限 (-x)" if is_exec else "已添加可执行权限 (+x)")
                    if self._is_zh
                    else ("Removed executable bit (-x)" if is_exec else "Marked executable (+x)")
                )
        except OSError as exc:
            self._set_notice(f"chmod failed: {exc}")

    @Slot()
    def copySelectedPath(self) -> None:
        pane = self._focused_pane()
        if pane.in_archive and pane.archive_path is not None:
            target = str(pane.archive_path)
        else:
            target = pane.selected_path or str(pane.cwd)
        cb = QGuiApplication.clipboard()
        if cb is not None:
            cb.setText(target)
        self._set_notice(f"{self._tr('copied_path')} · {Path(target).name}")

    @Slot()
    def smartCopySelected(self) -> None:
        """Duplicate selected file via `nuka-files copy` / Btrfs reflink with safe fallback."""
        pane = self._focused_pane()
        if pane.in_archive or not pane.selected_path or pane.selected_path.startswith("archive://"):
            self._set_notice(self._tr("select_file_copy"))
            return
        src = Path(pane.selected_path)
        if not src.is_file():
            self._set_notice(self._tr("reflink_files_only"))
            return

        dst = src.with_name(f"{src.stem}_copy{src.suffix}")
        counter = 2
        while dst.exists():
            dst = src.with_name(f"{src.stem}_copy{counter}{src.suffix}")
            counter += 1

        mode = "StandardCopy"
        if self._nuka_files_bin:
            try:
                proc = subprocess.run(
                    [self._nuka_files_bin, "copy", str(src), str(dst)],
                    capture_output=True,
                    text=True,
                    timeout=5.0,
                    check=False,
                    creationflags=_SUBPROC_FLAGS,
                )
                if proc.returncode == 0 and dst.exists():
                    mode = "BtrfsReflink" if "BtrfsReflink" in proc.stdout else "StandardCopy"
                    self._git_cache.clear()
                    pane.reload(is_zh=self._is_zh)
                    pane.selected_path = str(dst)
                    self.workspaceChanged.emit()
                    self._refresh_preview()
                    self._set_notice(f"{self._tr('copied')} {dst.name} ({mode})")
                    self._schedule_git_for_dir(pane.cwd, force=True)
                    return
            except (OSError, subprocess.SubprocessError):
                pass

        if os.name == "posix":
            try:
                proc = subprocess.run(
                    ["cp", "--reflink=always", "--", str(src), str(dst)],
                    capture_output=True,
                    timeout=5.0,
                    check=False,
                )
                if proc.returncode == 0 and dst.exists():
                    mode = "BtrfsReflink"
            except (OSError, subprocess.SubprocessError):
                pass

        if not dst.exists():
            try:
                shutil.copy2(src, dst)
            except OSError as exc:
                self._set_notice(f"{self._tr('copy_failed')}: {exc}")
                return

        self._git_cache.clear()
        pane.reload(is_zh=self._is_zh)
        pane.selected_path = str(dst)
        self.workspaceChanged.emit()
        self._refresh_preview()
        self._set_notice(f"{self._tr('copied')} {dst.name} ({mode})")
        self._schedule_git_for_dir(pane.cwd, force=True)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="NukaOS Native File Manager & Portal FileChooser")
    parser.add_argument("directory", nargs="?", default=None, help="Initial directory or archive to open")
    parser.add_argument("--theme", choices=["dark", "light"], default=None, help="Override theme polarity")
    parser.add_argument("--lang", default=None, help="Override UI language (en|zh)")
    parser.add_argument(
        "--picker-mode",
        choices=["open-file", "open-files", "open-dir", "save-file"],
        default="",
        help="Run as native XDG FileChooser dialog and emit JSON URI list to stdout",
    )
    parser.add_argument("--start-dir", default=None, help="Starting directory for picker mode")
    parser.add_argument("--filters", default="", help="JSON or glob filter list for picker mode")
    parser.add_argument("--suggested-name", default="", help="Suggested filename for save-file picker mode")
    parser.add_argument("--title", default="", help="Dialog window title for picker mode")
    args, qt_args = parser.parse_known_args(argv)

    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")
    app = QGuiApplication([sys.argv[0], *qt_args])
    app.setApplicationName("Nuka Files")
    app.setOrganizationName("NukaOS")

    initial_dir = Path.home()
    open_archive_target: Path | None = None
    target_arg = args.start_dir or args.directory
    if target_arg:
        raw_arg = str(target_arg).strip()
        if raw_arg.startswith("file://"):
            parsed_uri = urllib.parse.urlparse(raw_arg)
            raw_arg = urllib.parse.unquote(parsed_uri.path)
            if os.name == "nt" and len(raw_arg) >= 3 and raw_arg[0] == "/" and raw_arg[2] == ":":
                raw_arg = raw_arg[1:]
        cand = Path(raw_arg).expanduser()
        try:
            resolved = cand.resolve()
            if resolved.is_dir():
                initial_dir = resolved
            elif resolved.is_file() and is_supported_archive(resolved) and not args.picker_mode:
                initial_dir = resolved.parent
                open_archive_target = resolved
            elif resolved.exists() and resolved.parent.is_dir():
                initial_dir = resolved.parent
        except OSError:
            pass
    bridge = FilesBridge(
        initial_dir=initial_dir,
        theme_override=args.theme,
        lang_override=args.lang,
        picker_mode=args.picker_mode,
        picker_title=args.title,
        picker_filters=args.filters,
        picker_suggested_name=args.suggested_name,
    )
    if open_archive_target is not None:
        bridge.openArchive(0, str(open_archive_target))
    app.setDesktopFileName("nuka-files")
    app.setFont(QFont(bridge.uiFont, 10))

    engine = QQmlApplicationEngine()
    engine.rootContext().setContextProperty("files", bridge)
    engine.load(QUrl.fromLocalFile(str(SCRIPT_DIR / "qml" / "Main.qml")))
    if not engine.rootObjects():
        return 1
    rc = app.exec()
    if args.picker_mode:
        if not bridge._picker_result_emitted:
            bridge._emit_picker_json(True, [])
        return bridge._picker_exit_code
    return rc


if __name__ == "__main__":
    sys.exit(main())
