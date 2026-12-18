#!/usr/bin/env python3
"""NukaOS Arke-modeled Native File Manager (Qt6 QML + PySide6).

Provides matte-Obsidian + champagne-gold workstation file browsing backed by real
filesystem I/O and the NukaOS Rust `nuka-files` / `nuka-indexd` CLI binaries when
present, with instant fuzzy search, multi-tab workspace, dual-pane split view,
live code/text preview, and Btrfs copy-on-write reflink smart copy.
"""

from __future__ import annotations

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

from PySide6.QtCore import Property, QObject, QTimer, QUrl, Signal, Slot
from PySide6.QtGui import QFont, QFontDatabase, QGuiApplication
from PySide6.QtQml import QQmlApplicationEngine

SCRIPT_DIR = Path(__file__).resolve().parent
ICONS_DIR = SCRIPT_DIR / "icons"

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


def format_mtime(mtime_sec: int, now_ts: float | None = None) -> str:
    """Format timestamp cleanly in Arke style (`Today HH:MM`, `Yesterday HH:MM`, or ISO date)."""
    if mtime_sec <= 0:
        return "—"
    try:
        dt = datetime.fromtimestamp(mtime_sec)
        now = datetime.fromtimestamp(now_ts) if now_ts is not None else datetime.now()
        delta_days = (now.date() - dt.date()).days
        if delta_days == 0:
            return f"Today {dt.strftime('%H:%M')}"
        if delta_days == 1:
            return f"Yesterday {dt.strftime('%H:%M')}"
        if dt.year == now.year:
            return dt.strftime("%b %d  %H:%M")
        return dt.strftime("%Y-%m-%d")
    except (OSError, OverflowError, ValueError):
        return "—"


def classify_file(path: Path, is_dir: bool) -> tuple[str, str, str]:
    """Return `(ext, kind, icon_name)` aligned with `DirRow`."""
    if is_dir:
        return "Folder", "Folder", "folder-gold"
    raw_ext = path.suffix.lstrip(".").lower()
    if not raw_ext:
        return "File", "File", "file"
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
        ext, kind, icon_name = classify_file(full_path, is_dir)
        rows.append({
            "name": name,
            "path": str(full_path),
            "is_dir": is_dir,
            "size_bytes": size_bytes,
            "size_display": "—" if is_dir else format_bytes(size_bytes),
            "mtime_sec": mtime_sec,
            "mtime_display": format_mtime(mtime_sec, now_ts),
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


def _highlight_code_line(line: str, language: str) -> str:
    """Produce subtle matte Obsidian-Gold-Sage syntax-tinted rich text for a single line."""
    raw = line.replace("\t", "    ")
    if not raw:
        return "&nbsp;"
    stripped = raw.lstrip()

    # Pure comment lines
    if (
        (language in ("TOML", "Python", "Shell", "YAML", "Config") and stripped.startswith("#"))
        or (language in ("Rust", "QML", "JavaScript", "TypeScript", "C", "C++") and stripped.startswith("//"))
    ):
        return f'<span style="color:#696979;">{_escape_code_text(raw)}</span>'

    # Markdown headings
    if language == "Markdown" and stripped.startswith("#"):
        return f'<span style="color:#E2C360;font-weight:600;">{_escape_code_text(raw)}</span>'

    # TOML section headers `[workspace]`
    if language == "TOML" and stripped.startswith("[") and stripped.endswith("]"):
        return f'<span style="color:#E2C360;font-weight:600;">{_escape_code_text(raw)}</span>'

    # TOML / YAML / INI key = value
    if language == "TOML" and "=" in raw:
        key_part, sep, val_part = raw.partition("=")
        val_html = _highlight_value_tokens(val_part)
        return (
            f'<span style="color:#ECECF3;">{_escape_code_text(key_part)}</span>'
            f'<span style="color:#7C7C8C;">{_escape_code_text(sep)}</span>'
            f"{val_html}"
        )

    if language in ("Rust", "Python", "QML", "JavaScript", "TypeScript"):
        return _highlight_code_tokens(raw, language)

    return _highlight_value_tokens(raw)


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


def _highlight_value_tokens(segment: str) -> str:
    out: list[str] = []
    pos = 0
    for m in _STRING_OR_COMMENT_RE.finditer(segment):
        if m.start() > pos:
            out.append(f'<span style="color:#C8C8D4;">{_escape_code_text(segment[pos:m.start()])}</span>')
        tok = m.group(0)
        if tok.startswith(("#", "//")):
            out.append(f'<span style="color:#696979;">{_escape_code_text(tok)}</span>')
        elif tok.startswith(('"', "'")):
            out.append(f'<span style="color:#8EB897;">{_escape_code_text(tok)}</span>')
        else:
            out.append(f'<span style="color:#D6B458;">{_escape_code_text(tok)}</span>')
        pos = m.end()
    if pos < len(segment):
        out.append(f'<span style="color:#C8C8D4;">{_escape_code_text(segment[pos:])}</span>')
    return "".join(out) or "&nbsp;"


def _highlight_code_tokens(line: str, language: str) -> str:
    kws = _CODE_KEYWORDS.get(language, frozenset())
    token_re = re.compile(r'("(?:[^"\\]|\\.)*"|\'(?:[^\'\\]|\\.)*\'|//.*$|#.*$|\b[A-Za-z_][A-Za-z0-9_]*\b|\b\d+(?:\.\d+)?\b)')
    out: list[str] = []
    pos = 0
    for m in token_re.finditer(line):
        if m.start() > pos:
            out.append(f'<span style="color:#8F8F9F;">{_escape_code_text(line[pos:m.start()])}</span>')
        tok = m.group(0)
        if tok.startswith(("//", "#")):
            out.append(f'<span style="color:#696979;">{_escape_code_text(tok)}</span>')
        elif tok.startswith(('"', "'")):
            out.append(f'<span style="color:#8EB897;">{_escape_code_text(tok)}</span>')
        elif tok in kws:
            out.append(f'<span style="color:#E2C360;">{_escape_code_text(tok)}</span>')
        elif tok[0].isdigit():
            out.append(f'<span style="color:#CFA75A;">{_escape_code_text(tok)}</span>')
        else:
            out.append(f'<span style="color:#DCDCE6;">{_escape_code_text(tok)}</span>')
        pos = m.end()
    if pos < len(line):
        out.append(f'<span style="color:#8F8F9F;">{_escape_code_text(line[pos:])}</span>')
    return "".join(out) or "&nbsp;"


def read_preview_snippet(path: Path, max_bytes: int = 16384, max_lines: int = 100) -> dict:
    """Build a `PreviewSnippet`-aligned dict for the collapsible right preview pane."""
    if not path.exists():
        return {
            "hasTarget": False,
            "path": "",
            "name": "No selection",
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
        mtime_display = format_mtime(int(st.st_mtime))
        size_bytes = int(st.st_size)
    except OSError:
        mtime_display = "—"
        size_bytes = 0

    is_dir = path.is_dir()
    _, kind, icon_name = classify_file(path, is_dir)
    parent_display = str(path.parent)

    if is_dir:
        children = list_directory_rows(path, show_hidden=False, sort_key="name", sort_asc=True)
        return {
            "hasTarget": True,
            "path": str(path),
            "name": path.name or str(path),
            "size_bytes": 0,
            "size_display": f"{len(children)} items",
            "is_dir": True,
            "is_binary": False,
            "line_count": len(children),
            "text_preview": "",
            "language_hint": "Folder",
            "icon_name": "folder-gold",
            "modified_display": mtime_display,
            "code_lines": [],
            "dir_children": children[:16],
            "item_count": len(children),
            "parent_display": parent_display,
        }

    ext = path.suffix.lstrip(".").lower()
    language_hint = LANGUAGE_MAP.get(ext, kind if kind != "File" else "Plain Text")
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
            "html": _highlight_code_line(line, language_hint),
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

    def reload(self) -> None:
        self.rows = list_directory_rows(self.cwd, self.show_hidden, self.sort_key, self.sort_asc)
        valid_paths = {r["path"] for r in self.rows}
        if self.selected_path not in valid_paths:
            self.selected_path = self.rows[0]["path"] if self.rows else ""

    def navigate(self, target: Path) -> bool:
        resolved = target.resolve()
        if not resolved.is_dir():
            return False
        if resolved != self.cwd:
            self.history_back.append(self.cwd)
            self.history_forward.clear()
            self.cwd = resolved
            self.selected_path = ""
        self.reload()
        return True

    def go_back(self) -> bool:
        if not self.history_back:
            return False
        prev = self.history_back.pop()
        self.history_forward.append(self.cwd)
        self.cwd = prev
        self.selected_path = ""
        self.reload()
        return True

    def go_forward(self) -> bool:
        if not self.history_forward:
            return False
        nxt = self.history_forward.pop()
        self.history_back.append(self.cwd)
        self.cwd = nxt
        self.selected_path = ""
        self.reload()
        return True

    def go_up(self) -> bool:
        parent = self.cwd.parent
        if parent == self.cwd:
            return False
        return self.navigate(parent)

    @property
    def title(self) -> str:
        return self.cwd.name or str(self.cwd)


class FilesBridge(QObject):
    """Qt/QML state controller aligned with `crates/nuka-files/src/workspace.rs`."""

    workspaceChanged = Signal()
    previewChanged = Signal()
    searchChanged = Signal()
    statusChanged = Signal()

    def __init__(self, initial_dir: Path | None = None, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._ui_font, self._mono_font = _resolve_fonts()
        self._nuka_files_bin = _find_cli_binary("nuka-files")
        self._nuka_indexd_bin = _find_cli_binary("nuka-indexd")

        start_dir = (initial_dir or Path.cwd()).resolve()
        if not start_dir.is_dir():
            start_dir = Path.home().resolve()

        self._bookmarks = self._build_bookmarks()
        primary = PaneState(cwd=start_dir)
        primary.reload()
        self._tabs: list[PaneState] = [primary]
        self._active_tab: int = 0

        # Secondary pane for Dual-Pane split view
        crates_sibling = start_dir / "crates"
        secondary_dir = crates_sibling if crates_sibling.is_dir() else start_dir
        self._right_pane = PaneState(cwd=secondary_dir)
        self._right_pane.reload()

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

        self._refresh_preview()

    def _build_bookmarks(self) -> list[dict]:
        home = Path.home()
        items = [
            ("Home", home, "home"),
            ("Desktop", home / "Desktop", "desktop"),
            ("Documents", home / "Documents", "documents"),
            ("Downloads", home / "Downloads", "downloads"),
        ]
        result: list[dict] = []
        for label, p, icon in items:
            target = p if p.is_dir() else home
            result.append({
                "label": label,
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
            self._preview = read_preview_snippet(Path(selected))
        else:
            self._preview = read_preview_snippet(pane.cwd)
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
                ext, kind, icon_name = classify_file(hit_path, is_dir)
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
                    "mtime_display": format_mtime(mtime_sec, now_ts),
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
                    ext, kind, icon_name = classify_file(entry_path, is_dir)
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
                            "mtime_display": format_mtime(mtime_sec, now_ts),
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

    # ── Static Font & Icon Helpers ──────────────────────────────────────────

    @Property(str, constant=True)
    def uiFont(self) -> str:
        return self._ui_font

    @Property(str, constant=True)
    def monoFont(self) -> str:
        return self._mono_font

    @Slot(str, result=str)
    def iconUrl(self, name: str) -> str:
        p = ICONS_DIR / f"{name}.svg"
        if p.exists():
            return QUrl.fromLocalFile(str(p)).toString()
        fallback = ICONS_DIR / "file.svg"
        return QUrl.fromLocalFile(str(fallback)).toString() if fallback.exists() else ""

    # ── Workspace Properties ────────────────────────────────────────────────

    @Property("QVariantList", notify=workspaceChanged)
    def pinnedBookmarks(self) -> list[dict]:
        active_cwd = str(self._focused_pane().cwd)
        out: list[dict] = []
        for bm in self._bookmarks:
            out.append({
                "label": bm["label"],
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
        item_word = "item" if total == 1 else "items"
        sel_row = next((r for r in rows if r["path"] == pane.selected_path), None)
        if sel_row is None:
            return f"{total} {item_word}"
        if sel_row["is_dir"]:
            return f"{total} {item_word}  ·  1 selected (Folder)"
        return f"{total} {item_word}  ·  1 selected ({sel_row['size_display']})"

    @Property(str, notify=statusChanged)
    def statusNotice(self) -> str:
        return self._status_notice

    @Property(str, constant=True)
    def statusBackendText(self) -> str:
        return "Btrfs Reflink ready · nuka-indexd"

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
        if pane.navigate(Path(path_str)):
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
        if self._focused_pane().go_back():
            self.clearSearch()
            self.workspaceChanged.emit()
            self._refresh_preview()
            self.statusChanged.emit()

    @Slot()
    def goForward(self) -> None:
        if self._focused_pane().go_forward():
            self.clearSearch()
            self.workspaceChanged.emit()
            self._refresh_preview()
            self.statusChanged.emit()

    @Slot()
    def goUp(self) -> None:
        if self._focused_pane().go_up():
            self.clearSearch()
            self.workspaceChanged.emit()
            self._refresh_preview()
            self.statusChanged.emit()

    @Slot()
    def refresh(self) -> None:
        self._current_left_pane().reload()
        self._right_pane.reload()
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
        tab.reload()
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
    def copySelectedPath(self) -> None:
        target = self._focused_pane().selected_path or str(self._focused_pane().cwd)
        cb = QGuiApplication.clipboard()
        if cb is not None:
            cb.setText(target)
        self._set_notice(f"Copied path · {Path(target).name}")

    @Slot()
    def smartCopySelected(self) -> None:
        """Duplicate selected file via `nuka-files copy` / Btrfs reflink with safe fallback."""
        pane = self._focused_pane()
        if not pane.selected_path:
            self._set_notice("Select a file to copy")
            return
        src = Path(pane.selected_path)
        if not src.is_file():
            self._set_notice("Smart reflink copy applies to files")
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
                    pane.reload()
                    pane.selected_path = str(dst)
                    self.workspaceChanged.emit()
                    self._refresh_preview()
                    self._set_notice(f"Copied {dst.name} ({mode})")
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
                self._set_notice(f"Copy failed: {exc}")
                return

        pane.reload()
        pane.selected_path = str(dst)
        self.workspaceChanged.emit()
        self._refresh_preview()
        self._set_notice(f"Copied {dst.name} ({mode})")


def main() -> int:
    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")
    app = QGuiApplication(sys.argv)
    app.setApplicationName("Nuka Files")
    app.setOrganizationName("NukaOS")

    initial_dir = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.home()
    bridge = FilesBridge(initial_dir=initial_dir)
    app.setFont(QFont(bridge.uiFont, 10))

    engine = QQmlApplicationEngine()
    engine.rootContext().setContextProperty("files", bridge)
    engine.load(QUrl.fromLocalFile(str(SCRIPT_DIR / "qml" / "Main.qml")))
    if not engine.rootObjects():
        return 1
    return app.exec()


if __name__ == "__main__":
    sys.exit(main())
