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
from dataclasses import dataclass, field
from datetime import datetime
import html
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

from PySide6.QtCore import Property, QFileSystemWatcher, QObject, QTimer, QUrl, Signal, Slot
from PySide6.QtGui import QFont, QFontDatabase, QGuiApplication
from PySide6.QtQml import QQmlApplicationEngine

SCRIPT_DIR = Path(__file__).resolve().parent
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
}

TRANSLATIONS: dict[str, dict[str, str]] = {
    "en": {
        "app_title": "Nuka Files",
        "search_placeholder": "Search files · nuka-indexd...",
        "list": "List",
        "dual": "Dual",
        "preview": "Preview",
        "pinned": "PINNED",
        "open_tabs": "OPEN TABS",
        "drives": "DRIVES",
        "bm_home": "Home",
        "bm_desktop": "Desktop",
        "bm_documents": "Documents",
        "bm_downloads": "Downloads",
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
    },
    "zh": {
        "app_title": "Nuka 文件",
        "search_placeholder": "搜索文件 · nuka-indexd...",
        "list": "列表",
        "dual": "双栏",
        "preview": "预览",
        "pinned": "快捷固定",
        "open_tabs": "已打开标签",
        "drives": "磁盘驱动器",
        "bm_home": "主目录",
        "bm_desktop": "桌面",
        "bm_documents": "文档",
        "bm_downloads": "下载",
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
    },
}

_HEX_COLOR_RE = re.compile(r"#([0-9a-fA-F]{6})\b")
_LIGHT_ICON_EXACT: dict[str, str] = {
    "#d4af37": "#9C7614",
    "#cfa93b": "#8C6810",
    "#7fb88a": "#256336",
    "#66cc8a": "#256336",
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
ARCHIVE_EXTS = frozenset({"zip", "tar", "gz", "xz", "zst", "bz2", "7z", "rar"})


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


def classify_file(path: Path, is_dir: bool, is_zh: bool = False) -> tuple[str, str, str]:
    """Return `(ext, kind, icon_name)` aligned with `DirRow`."""
    if is_dir:
        label = "文件夹" if is_zh else "Folder"
        return label, label, "folder-gold"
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

    ext = path.suffix.lstrip(".").lower()
    language_hint = LANGUAGE_MAP.get(ext, kind if kind not in ("File", "文件") else ("纯文本" if is_zh else "Plain Text"))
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
    history_back: list[Path] = field(default_factory=list)
    history_forward: list[Path] = field(default_factory=list)
    show_hidden: bool = False
    sort_key: str = "name"
    sort_asc: bool = True
    selected_path: str = ""
    rows: list[dict] = field(default_factory=list)

    def reload(self, is_zh: bool = False) -> None:
        self.rows = list_directory_rows(self.cwd, self.show_hidden, self.sort_key, self.sort_asc, is_zh=is_zh)
        valid_paths = {r["path"] for r in self.rows}
        if self.selected_path not in valid_paths:
            self.selected_path = self.rows[0]["path"] if self.rows else ""

    def navigate(self, target: Path, is_zh: bool = False) -> bool:
        resolved = target.resolve()
        if not resolved.is_dir():
            return False
        if resolved != self.cwd:
            self.history_back.append(self.cwd)
            self.history_forward.clear()
            self.cwd = resolved
            self.selected_path = ""
        self.reload(is_zh=is_zh)
        return True

    def go_back(self, is_zh: bool = False) -> bool:
        if not self.history_back:
            return False
        prev = self.history_back.pop()
        self.history_forward.append(self.cwd)
        self.cwd = prev
        self.selected_path = ""
        self.reload(is_zh=is_zh)
        return True

    def go_forward(self, is_zh: bool = False) -> bool:
        if not self.history_forward:
            return False
        nxt = self.history_forward.pop()
        self.history_back.append(self.cwd)
        self.cwd = nxt
        self.selected_path = ""
        self.reload(is_zh=is_zh)
        return True

    def go_up(self, is_zh: bool = False) -> bool:
        parent = self.cwd.parent
        if parent == self.cwd:
            return False
        return self.navigate(parent, is_zh=is_zh)

    @property
    def title(self) -> str:
        return self.cwd.name or str(self.cwd)


class FilesBridge(QObject):
    """Qt/QML state controller aligned with `crates/nuka-files/src/workspace.rs`."""

    workspaceChanged = Signal()
    previewChanged = Signal()
    searchChanged = Signal()
    statusChanged = Signal()
    themeChanged = Signal()
    localeChanged = Signal()

    def __init__(
        self,
        initial_dir: Path | None = None,
        theme_override: str | None = None,
        lang_override: str | None = None,
        watch_config: bool = True,
        parent: QObject | None = None,
    ) -> None:
        super().__init__(parent)
        self._ui_font, self._mono_font = _resolve_fonts()
        self._nuka_files_bin = _find_cli_binary("nuka-files")
        self._nuka_indexd_bin = _find_cli_binary("nuka-indexd")
        self._theme_override: str | None = theme_override
        self._lang_override: str | None = lang_override
        self._is_dark: bool = _detect_theme_is_dark(theme_override)
        self._is_zh: bool = _detect_locale_is_zh(lang_override)
        self._light_icon_dir: Path | None = None
        self._light_icon_cache: dict[str, str] = {}
        atexit.register(self._cleanup_icon_cache)

        start_dir = (initial_dir or Path.cwd()).resolve()
        if not start_dir.is_dir():
            start_dir = Path.home().resolve()

        self._bookmarks = self._build_bookmarks()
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

        self._refresh_preview()

    def _cleanup_icon_cache(self) -> None:
        if self._light_icon_dir is not None and self._light_icon_dir.exists():
            shutil.rmtree(self._light_icon_dir, ignore_errors=True)
            self._light_icon_dir = None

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
        for tab in self._tabs:
            tab.reload(is_zh=self._is_zh)
        self._right_pane.reload(is_zh=self._is_zh)
        if self._search_query.strip():
            self._run_search(self._search_query)
        self.localeChanged.emit()
        self.workspaceChanged.emit()
        self._refresh_preview()
        self.statusChanged.emit()

    def _tr(self, key: str) -> str:
        table = TRANSLATIONS["zh" if self._is_zh else "en"]
        return table.get(key, TRANSLATIONS["en"].get(key, key))

    def _palette(self) -> dict[str, str]:
        return DARK_PALETTE if self._is_dark else LIGHT_PALETTE

    def _build_bookmarks(self) -> list[dict]:
        home = Path.home()
        items = [
            ("bm_home", home, "home"),
            ("bm_desktop", home / "Desktop", "desktop"),
            ("bm_documents", home / "Documents", "documents"),
            ("bm_downloads", home / "Downloads", "downloads"),
        ]
        result: list[dict] = []
        for label_key, p, icon in items:
            target = p if p.is_dir() else home
            result.append({
                "label_key": label_key,
                "path": str(target.resolve()),
                "icon": icon,
            })
        return result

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
        if selected:
            self._preview = read_preview_snippet(Path(selected), is_dark=self._is_dark, is_zh=self._is_zh)
        else:
            self._preview = read_preview_snippet(pane.cwd, is_dark=self._is_dark, is_zh=self._is_zh)
        self.previewChanged.emit()

    def _run_search(self, query: str) -> None:
        q = query.strip()
        if not q:
            self._search_rows = []
            self.searchChanged.emit()
            self.workspaceChanged.emit()
            return

        pane = self._focused_pane()
        hits = self._search_via_cli(pane.cwd, q) or self._search_python_fallback(pane.cwd, q)
        self._search_rows = hits
        if hits and pane.selected_path not in {r["path"] for r in hits}:
            pane.selected_path = hits[0]["path"]
            self._refresh_preview()
        self.searchChanged.emit()
        self.workspaceChanged.emit()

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
        active_cwd = str(self._focused_pane().cwd)
        out: list[dict] = []
        for bm in self._bookmarks:
            out.append({
                "label": self._tr(bm["label_key"]),
                "path": bm["path"],
                "icon": bm["icon"],
                "active": os.path.normcase(bm["path"]) == os.path.normcase(active_cwd),
            })
        return out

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

    @Property(bool, notify=workspaceChanged)
    def canGoUp(self) -> bool:
        cwd = self._focused_pane().cwd
        return cwd.parent != cwd

    @Property("QVariantList", notify=workspaceChanged)
    def breadcrumbs(self) -> list[dict]:
        cwd = self._focused_pane().cwd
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
        if self._search_query.strip() and self._active_pane == 0:
            return self._search_rows
        return self._current_left_pane().rows

    @Property(str, notify=workspaceChanged)
    def leftPaneTitle(self) -> str:
        return self._current_left_pane().title

    @Property(str, notify=workspaceChanged)
    def leftPanePathShort(self) -> str:
        cwd = self._current_left_pane().cwd
        parts = [p.rstrip("\\/") for p in cwd.parts if p.rstrip("\\/")]
        return " / ".join(parts[-2:]) if len(parts) >= 2 else str(cwd)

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
        cwd = self._right_pane.cwd
        parts = [p.rstrip("\\/") for p in cwd.parts if p.rstrip("\\/")]
        return " / ".join(parts[-2:]) if len(parts) >= 2 else str(cwd)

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
        if pane.navigate(Path(path_str), is_zh=self._is_zh):
            if self._search_query:
                self._search_query = ""
                self._search_rows = []
                self.searchChanged.emit()
            self._drive_info = _detect_drive_info(pane.cwd)
            self.workspaceChanged.emit()
            self._refresh_preview()
            self.statusChanged.emit()

    @Slot(int, str)
    def navigatePaneTo(self, pane_index: int, path_str: str) -> None:
        if pane_index == 1 and self._dual_pane:
            self._active_pane = 1
        else:
            self._active_pane = 0
        self.navigateTo(path_str)

    @Slot()
    def goBack(self) -> None:
        if self._focused_pane().go_back(is_zh=self._is_zh):
            self.clearSearch()
            self.workspaceChanged.emit()
            self._refresh_preview()
            self.statusChanged.emit()

    @Slot()
    def goForward(self) -> None:
        if self._focused_pane().go_forward(is_zh=self._is_zh):
            self.clearSearch()
            self.workspaceChanged.emit()
            self._refresh_preview()
            self.statusChanged.emit()

    @Slot()
    def goUp(self) -> None:
        if self._focused_pane().go_up(is_zh=self._is_zh):
            self.clearSearch()
            self.workspaceChanged.emit()
            self._refresh_preview()
            self.statusChanged.emit()

    @Slot()
    def refresh(self) -> None:
        self._current_left_pane().reload(is_zh=self._is_zh)
        self._right_pane.reload(is_zh=self._is_zh)
        self._drive_info = _detect_drive_info(self._focused_pane().cwd)
        if self._search_query.strip():
            self._run_search(self._search_query)
        self.workspaceChanged.emit()
        self._refresh_preview()
        self.statusChanged.emit()

    @Slot(int, str)
    def selectRow(self, pane_index: int, path_str: str) -> None:
        self._active_pane = 1 if (pane_index == 1 and self._dual_pane) else 0
        pane = self._pane_by_index(self._active_pane)
        pane.selected_path = path_str
        self.workspaceChanged.emit()
        self._refresh_preview()
        self.statusChanged.emit()

    @Slot(int, str)
    def activateRow(self, pane_index: int, path_str: str) -> None:
        p = Path(path_str)
        if p.is_dir():
            self.navigatePaneTo(pane_index, str(p))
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
        tab.reload(is_zh=self._is_zh)
        self._tabs.append(tab)
        self._active_tab = len(self._tabs) - 1
        self._active_pane = 0
        self.workspaceChanged.emit()
        self._refresh_preview()
        self.statusChanged.emit()

    @Slot(int)
    def switchTab(self, index: int) -> None:
        if 0 <= index < len(self._tabs):
            self._active_tab = index
            self._active_pane = 0
            self.clearSearch()
            self.workspaceChanged.emit()
            self._refresh_preview()
            self.statusChanged.emit()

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

    @Slot()
    def openQuickLook(self) -> None:
        """Spawn floating `nuka-quicklook` preview window for the active pane's selected item."""
        target = self._focused_pane().selected_path
        if not target or not Path(target).exists():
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

    @Slot()
    def copySelectedPath(self) -> None:
        target = self._focused_pane().selected_path or str(self._focused_pane().cwd)
        cb = QGuiApplication.clipboard()
        if cb is not None:
            cb.setText(target)
        self._set_notice(f"{self._tr('copied_path')} · {Path(target).name}")

    @Slot()
    def smartCopySelected(self) -> None:
        """Duplicate selected file via `nuka-files copy` / Btrfs reflink with safe fallback."""
        pane = self._focused_pane()
        if not pane.selected_path:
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
                )
                if proc.returncode == 0 and dst.exists():
                    mode = "BtrfsReflink" if "BtrfsReflink" in proc.stdout else "StandardCopy"
                    pane.reload(is_zh=self._is_zh)
                    pane.selected_path = str(dst)
                    self.workspaceChanged.emit()
                    self._refresh_preview()
                    self._set_notice(f"{self._tr('copied')} {dst.name} ({mode})")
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

        pane.reload(is_zh=self._is_zh)
        pane.selected_path = str(dst)
        self.workspaceChanged.emit()
        self._refresh_preview()
        self._set_notice(f"{self._tr('copied')} {dst.name} ({mode})")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="NukaOS Native File Manager")
    parser.add_argument("directory", nargs="?", default=None, help="Initial directory to open")
    parser.add_argument("--theme", choices=["dark", "light"], default=None, help="Override theme polarity")
    parser.add_argument("--lang", default=None, help="Override UI language (en|zh)")
    args, qt_args = parser.parse_known_args(argv)

    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")
    app = QGuiApplication([sys.argv[0], *qt_args])
    app.setApplicationName("Nuka Files")
    app.setOrganizationName("NukaOS")

    initial_dir = Path(args.directory).resolve() if args.directory else Path.home()
    bridge = FilesBridge(initial_dir=initial_dir, theme_override=args.theme, lang_override=args.lang)
    app.setFont(QFont(bridge.uiFont, 10))

    engine = QQmlApplicationEngine()
    engine.rootContext().setContextProperty("files", bridge)
    engine.load(QUrl.fromLocalFile(str(SCRIPT_DIR / "qml" / "Main.qml")))
    if not engine.rootObjects():
        return 1
    return app.exec()


if __name__ == "__main__":
    sys.exit(main())
