#!/usr/bin/env python3
"""NukaOS v2.0 System-Wide Quick Look (Qt6 QML + PySide6).

Floating liquid-glass multi-format file previewer invoked via `Space` in Nuka Files
or directly from the CLI (`nuka-quicklook <filepath> [--theme dark|light] [--lang en|zh]`).
Supports Images, Markdown, Syntax-Highlighted Code/Config/Text, PDF (`pdftoppm`),
Audio/Video (`ffprobe`), and Directories with live Obsidian Dark <-> Alabaster Light
theme reactivity and EN/ZH i18n.
"""

from __future__ import annotations

import argparse
import atexit
from datetime import datetime
import html
import json
import os
from pathlib import Path
import re
import shutil
import socket
import stat
import subprocess
import sys
import tempfile


def _try_overlayd_fast_path(argv: list[str]) -> int | None:
    if "--standalone" in argv or "-h" in argv or "--help" in argv or not hasattr(socket, "AF_UNIX"):
        return None
    xdg = os.environ.get("XDG_RUNTIME_DIR") or (f"/run/user/{os.getuid()}" if hasattr(os, "getuid") else "")
    sock_path = os.environ.get("NUKA_OVERLAYD_SOCK") or (os.path.join(xdg, "nuka", "overlayd.sock") if xdg else "")
    if not sock_path or not os.path.exists(sock_path):
        return None
    p = argparse.ArgumentParser(add_help=False)
    p.add_argument("filepath", nargs="?", default="")
    p.add_argument("--theme", choices=["dark", "light"], default=None)
    p.add_argument("--lang", default=None)
    ns, _ = p.parse_known_args(argv)
    if not ns.filepath:
        return None
    payload = {
        "overlay": "quicklook",
        "file": str(Path(ns.filepath).expanduser().resolve()),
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
from PySide6.QtGui import QFont, QFontDatabase, QGuiApplication, QImageReader  # noqa: E402
from PySide6.QtQml import QQmlApplicationEngine  # noqa: E402

SCRIPT_DIR = Path(__file__).resolve().parent
ICONS_DIR = SCRIPT_DIR / "icons"
NUKA_CONFIG_DIR = Path.home() / ".config" / "nuka"

DARK_PALETTE: dict[str, str] = {
    "glassBg": "#EE121218",
    "headerBg": "#F417171F",
    "specularBorder": "#2F2F3B",
    "innerGlint": "#20FFFFFF",
    "divider": "#252530",
    "surface": "#1E1E27",
    "surfaceHover": "#282834",
    "surfaceBorder": "#313140",
    "chipBg": "#1B1B24",
    "chipBorder": "#2B2B38",
    "codeBg": "#0C0C11",
    "codeHeaderBg": "#16161E",
    "codeBorder": "#262632",
    "calloutBg": "#1A1813",
    "tableHeaderBg": "#171720",
    "tableRowAltBg": "#13131A",
    "gold": "#D4AF37",
    "goldBtnStart": "#F0F1F6",
    "goldBtnEnd": "#E4E6EE",
    "goldBtnHoverStart": "#FFFFFF",
    "goldBtnHoverEnd": "#F0F1F6",
    "goldBtnBorder": "#D8DBE6",
    "goldBtnFg": "#101016",
    "goldText": "#E5C662",
    "goldTintBg": "#241F13",
    "goldTintBorder": "#4C401F",
    "textPrimary": "#F2F2F6",
    "textBody": "#DADAE2",
    "textSecondary": "#A0A0AE",
    "textMuted": "#727282",
    "inlineCodeBg": "#21202A",
    "inlineCodeFg": "#E6C765",
    "statusOk": "#7FB88A",
    "statusOkBg": "#112018",
    "statusOkBorder": "#254834",
    "scrollbarThumb": "#323242",
    "floatingPillBg": "#E616161E",
}

LIGHT_PALETTE: dict[str, str] = {
    "glassBg": "#F7F9F7F3",
    "headerBg": "#FAFAF8F4",
    "specularBorder": "#DDD9D0",
    "innerGlint": "#A0FFFFFF",
    "divider": "#E8E4DC",
    "surface": "#EFECE5",
    "surfaceHover": "#E5E0D7",
    "surfaceBorder": "#DDD8CE",
    "chipBg": "#EFECE5",
    "chipBorder": "#E1DDD3",
    "codeBg": "#F5F3EE",
    "codeHeaderBg": "#ECE8DF",
    "codeBorder": "#E0DCD2",
    "calloutBg": "#F5F2E9",
    "tableHeaderBg": "#EFECE4",
    "tableRowAltBg": "#F7F5F0",
    "gold": "#9C7614",
    "goldBtnStart": "#18181F",
    "goldBtnEnd": "#23232E",
    "goldBtnHoverStart": "#262632",
    "goldBtnHoverEnd": "#313140",
    "goldBtnBorder": "#18181F",
    "goldBtnFg": "#FFFFFF",
    "goldText": "#8A6510",
    "goldTintBg": "#F4EFE0",
    "goldTintBorder": "#D6C082",
    "textPrimary": "#1A191E",
    "textBody": "#2C2B33",
    "textSecondary": "#5C5B65",
    "textMuted": "#78767E",
    "inlineCodeBg": "#ECE8DF",
    "inlineCodeFg": "#725310",
    "statusOk": "#256336",
    "statusOkBg": "#E6F4EB",
    "statusOkBorder": "#A9D5B7",
    "scrollbarThumb": "#CEC9BE",
    "floatingPillBg": "#F0FAF8F4",
}

TRANSLATIONS: dict[str, dict[str, str]] = {
    "en": {
        "open": "Open",
        "copy_path": "Copy Path",
        "copied": "Copied",
        "ask_ai": "Ask AI",
        "fit": "Fit",
        "actual_size": "100%",
        "play_default": "Play in Default Player",
        "page": "Page",
        "pages": "pages",
        "lines": "lines",
        "items": "items",
        "item": "item",
        "folder": "Folder",
        "file": "File",
        "binary": "Binary",
        "duration": "Duration",
        "codec": "Codec",
        "bitrate": "Bitrate",
        "resolution": "Resolution",
        "sample_rate": "Sample Rate",
        "size": "Size",
        "modified": "Modified",
        "location": "Location",
        "format": "Format",
        "pdf_tool_hint": "Install poppler (pdftoppm) for inline PDF page rendering",
        "empty_file": "Empty file",
        "not_found": "File not found",
        "truncated_prefix": "Showing first",
    },
    "zh": {
        "open": "打开",
        "copy_path": "复制路径",
        "copied": "已复制",
        "ask_ai": "问 AI",
        "fit": "适应",
        "actual_size": "100%",
        "play_default": "用默认播放器打开",
        "page": "第",
        "pages": "页",
        "lines": "行",
        "items": "项",
        "item": "项",
        "folder": "文件夹",
        "file": "文件",
        "binary": "二进制文件",
        "duration": "时长",
        "codec": "编码",
        "bitrate": "码率",
        "resolution": "分辨率",
        "sample_rate": "采样率",
        "size": "大小",
        "modified": "修改时间",
        "location": "路径",
        "format": "格式",
        "pdf_tool_hint": "安装 poppler (pdftoppm) 后可逐页内联预览 PDF",
        "empty_file": "空文件",
        "not_found": "文件不存在",
        "truncated_prefix": "仅展示前",
    },
}

IMAGE_EXTS = frozenset({"png", "jpg", "jpeg", "webp", "svg", "gif", "bmp"})
MARKDOWN_EXTS = frozenset({"md", "markdown"})
PDF_EXTS = frozenset({"pdf"})
AUDIO_EXTS = frozenset({"mp3", "wav", "ogg", "flac", "m4a", "aac", "opus"})
VIDEO_EXTS = frozenset({"mp4", "mkv", "webm", "mov", "avi"})

LANGUAGE_MAP: dict[str, str] = {
    "rs": "Rust",
    "py": "Python",
    "qml": "QML",
    "lua": "Lua",
    "toml": "TOML",
    "json": "JSON",
    "jsonc": "JSON",
    "yaml": "YAML",
    "yml": "YAML",
    "sh": "Shell",
    "bash": "Shell",
    "zsh": "Shell",
    "css": "CSS",
    "html": "HTML",
    "htm": "HTML",
    "xml": "XML",
    "js": "JavaScript",
    "mjs": "JavaScript",
    "ts": "TypeScript",
    "tsx": "TypeScript",
    "jsx": "JavaScript",
    "c": "C",
    "h": "C Header",
    "cpp": "C++",
    "hpp": "C++",
    "cc": "C++",
    "go": "Go",
    "java": "Java",
    "sql": "SQL",
    "nix": "Nix",
    "rasi": "Rasi",
    "nft": "nftables",
    "ini": "Config",
    "cfg": "Config",
    "conf": "Config",
    "lock": "Lockfile",
    "txt": "Plain Text",
    "log": "Log",
    "csv": "CSV",
    "rst": "reST",
    "md": "Markdown",
    "markdown": "Markdown",
    "mermaid": "Mermaid",
}

_HEX_COLOR_RE = re.compile(r"#([0-9a-fA-F]{6})\b")
_LIGHT_ICON_EXACT: dict[str, str] = {
    "#d4af37": "#9C7614",
    "#7fb88a": "#256336",
    "#c8c8d4": "#4A4954",
    "#9b9ba8": "#5C5B66",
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
            if lum >= 0.60:
                return "#3D3C46"
            if lum >= 0.40:
                return "#555460"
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


def _resolve_fonts() -> tuple[str, str]:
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
                    "JetBrainsMono Nerd Font",
                    "JetBrains Mono",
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

    available = set(QFontDatabase.families())
    ui_font = next((f for f in ("Inter", "Inter Variable", "Noto Sans", "Sans Serif") if f in available), "Inter")
    mono_font = next(
        (f for f in ("JetBrainsMono Nerd Font", "JetBrains Mono", "Monospace") if f in available),
        "JetBrainsMono Nerd Font",
    )
    cjk_fallbacks = [f for f in ("Noto Sans CJK SC", "WenQuanYi Micro Hei") if f in available]
    if cjk_fallbacks:
        QFont.insertSubstitutions(ui_font, cjk_fallbacks)
        QFont.insertSubstitutions(mono_font, cjk_fallbacks)
    return ui_font, mono_font


def format_bytes(num_bytes: int) -> str:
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


def format_duration(seconds: float) -> str:
    if seconds <= 0:
        return "00:00"
    total = int(round(seconds))
    hrs, rem = divmod(total, 3600)
    mins, secs = divmod(rem, 60)
    if hrs > 0:
        return f"{hrs:02d}:{mins:02d}:{secs:02d}"
    return f"{mins:02d}:{secs:02d}"


def format_mtime(mtime_sec: int) -> str:
    if mtime_sec <= 0:
        return "—"
    try:
        return datetime.fromtimestamp(mtime_sec).strftime("%Y-%m-%d %H:%M")
    except (OSError, OverflowError, ValueError):
        return "—"


def _escape_code_text(text: str) -> str:
    return html.escape(text).replace(" ", "&nbsp;")


def _syntax_colors(is_dark: bool) -> dict[str, str]:
    if is_dark:
        return {
            "comment": "#6B6B7C",
            "keyword": "#E4C35C",
            "type": "#F0D98C",
            "key": "#ECECF4",
            "punct": "#848496",
            "plain": "#CECEDB",
            "string": "#8EB897",
            "number": "#D8AE56",
            "ident": "#DFDFE9",
        }
    return {
        "comment": "#83808C",
        "keyword": "#7C3F9C",
        "type": "#986B14",
        "key": "#1D1C24",
        "punct": "#686674",
        "plain": "#2C2B34",
        "string": "#2E6D41",
        "number": "#9C6115",
        "ident": "#202028",
    }


_CODE_KEYWORDS: dict[str, frozenset[str]] = {
    "Rust": frozenset({
        "pub", "fn", "let", "mut", "struct", "enum", "impl", "trait", "use", "mod",
        "match", "if", "else", "for", "while", "loop", "in", "return", "const", "static",
        "type", "where", "async", "await", "move", "ref", "self", "Self", "crate", "super",
    }),
    "Python": frozenset({
        "def", "class", "import", "from", "return", "if", "elif", "else", "for", "while",
        "in", "with", "as", "try", "except", "finally", "raise", "pass", "yield", "lambda",
        "and", "or", "not", "is", "async", "await", "None", "True", "False", "self",
    }),
    "QML": frozenset({
        "import", "property", "readonly", "required", "function", "signal", "var", "int",
        "string", "bool", "real", "color", "id", "true", "false", "if", "else", "return",
    }),
    "Lua": frozenset({
        "local", "function", "end", "if", "then", "else", "elseif", "for", "while", "do",
        "repeat", "until", "return", "in", "and", "or", "not", "true", "false", "nil",
    }),
    "Shell": frozenset({
        "if", "then", "else", "elif", "fi", "for", "while", "do", "done", "case", "esac",
        "in", "function", "local", "export", "readonly", "return", "exit", "set", "unset",
    }),
    "JavaScript": frozenset({
        "const", "let", "var", "function", "return", "if", "else", "for", "while", "export",
        "import", "from", "class", "new", "async", "await", "true", "false", "null",
    }),
    "TypeScript": frozenset({
        "const", "let", "var", "function", "return", "if", "else", "for", "while", "export",
        "import", "from", "class", "new", "async", "await", "type", "interface", "enum",
        "true", "false", "null",
    }),
    "C": frozenset({
        "int", "char", "void", "const", "static", "struct", "enum", "typedef", "return",
        "if", "else", "for", "while", "switch", "case", "break", "continue", "sizeof",
    }),
    "C++": frozenset({
        "int", "char", "void", "const", "static", "struct", "class", "enum", "namespace",
        "using", "auto", "return", "if", "else", "for", "while", "template", "typename",
    }),
    "Go": frozenset({
        "package", "import", "func", "type", "struct", "interface", "var", "const", "return",
        "if", "else", "for", "range", "go", "defer", "select", "case", "chan", "map",
    }),
    "CSS": frozenset({"@import", "@media", "@keyframes", "important"}),
    "Mermaid": frozenset({"flowchart", "graph", "subgraph", "end", "sequenceDiagram", "participant", "alt", "else", "opt", "Note", "TB", "LR", "TD"}),
}

_RUST_TYPES = frozenset({"Result", "Option", "Ok", "Err", "Some", "None", "Vec", "String", "Box", "Arc", "Rc", "Path", "PathBuf"})

_GENERIC_TOKEN_RE = re.compile(
    r'("(?:[^"\\]|\\.)*"|\'(?:[^\'\\]|\\.)*\'|//.*$|--.*$|#.*$|\b[A-Za-z_][A-Za-z0-9_]*\b|\b\d+(?:\.\d+)?\b)'
)
_VALUE_TOKEN_RE = re.compile(
    r'("(?:[^"\\]|\\.)*"|\'(?:[^\'\\]|\\.)*\'|#.*$|//.*$|\b(?:true|false|null|None)\b|\b\d+(?:\.\d+)?\b)'
)


def _highlight_value_tokens(segment: str, is_dark: bool) -> str:
    sc = _syntax_colors(is_dark)
    out: list[str] = []
    pos = 0
    for m in _VALUE_TOKEN_RE.finditer(segment):
        if m.start() > pos:
            out.append(f'<span style="color:{sc["plain"]};">{_escape_code_text(segment[pos:m.start()])}</span>')
        tok = m.group(0)
        if tok.startswith(("#", "//")):
            out.append(f'<span style="color:{sc["comment"]};">{_escape_code_text(tok)}</span>')
        elif tok.startswith(('"', "'")):
            out.append(f'<span style="color:{sc["string"]};">{_escape_code_text(tok)}</span>')
        else:
            out.append(f'<span style="color:{sc["number"]};">{_escape_code_text(tok)}</span>')
        pos = m.end()
    if pos < len(segment):
        out.append(f'<span style="color:{sc["plain"]};">{_escape_code_text(segment[pos:])}</span>')
    return "".join(out) or "&nbsp;"


def highlight_code_line(line: str, language: str, is_dark: bool = True) -> str:
    raw = line.replace("\t", "    ")
    if not raw:
        return "&nbsp;"
    stripped = raw.lstrip()
    sc = _syntax_colors(is_dark)

    if (
        (language in ("TOML", "Python", "Shell", "YAML", "Config", "Nix", "nftables") and stripped.startswith("#"))
        or (language in ("Rust", "QML", "JavaScript", "TypeScript", "C", "C++", "Go", "Java", "CSS") and stripped.startswith("//"))
        or (language in ("Lua", "SQL") and stripped.startswith("--"))
    ):
        return f'<span style="color:{sc["comment"]};">{_escape_code_text(raw)}</span>'

    if language == "TOML" and stripped.startswith("[") and stripped.endswith("]"):
        return f'<span style="color:{sc["keyword"]};font-weight:600;">{_escape_code_text(raw)}</span>'

    if language == "TOML" and "=" in raw:
        k_part, sep, v_part = raw.partition("=")
        return (
            f'<span style="color:{sc["key"]};">{_escape_code_text(k_part)}</span>'
            f'<span style="color:{sc["punct"]};">{_escape_code_text(sep)}</span>'
            f"{_highlight_value_tokens(v_part, is_dark)}"
        )

    if language in ("YAML", "JSON") and ":" in raw and not stripped.startswith(("-", "{", "}", "[", "]")):
        k_part, sep, v_part = raw.partition(":")
        return (
            f'<span style="color:{sc["type"]};">{_escape_code_text(k_part)}</span>'
            f'<span style="color:{sc["punct"]};">{_escape_code_text(sep)}</span>'
            f"{_highlight_value_tokens(v_part, is_dark)}"
        )

    kws = _CODE_KEYWORDS.get(language, frozenset())
    if not kws:
        return _highlight_value_tokens(raw, is_dark)

    out: list[str] = []
    pos = 0
    for m in _GENERIC_TOKEN_RE.finditer(raw):
        if m.start() > pos:
            out.append(f'<span style="color:{sc["punct"]};">{_escape_code_text(raw[pos:m.start()])}</span>')
        tok = m.group(0)
        if (tok.startswith("//") and language not in ("Python", "Shell", "YAML", "TOML")) or (
            tok.startswith("#") and language in ("Python", "Shell", "YAML", "TOML", "Config")
        ) or (tok.startswith("--") and language in ("Lua", "SQL")):
            out.append(f'<span style="color:{sc["comment"]};">{_escape_code_text(tok)}</span>')
        elif tok.startswith(('"', "'")):
            out.append(f'<span style="color:{sc["string"]};">{_escape_code_text(tok)}</span>')
        elif tok in kws:
            out.append(f'<span style="color:{sc["keyword"]};">{_escape_code_text(tok)}</span>')
        elif tok in _RUST_TYPES or (len(tok) > 1 and tok[0].isupper() and any(ch.islower() for ch in tok[1:])):
            out.append(f'<span style="color:{sc["type"]};">{_escape_code_text(tok)}</span>')
        elif tok[0].isdigit():
            out.append(f'<span style="color:{sc["number"]};">{_escape_code_text(tok)}</span>')
        else:
            out.append(f'<span style="color:{sc["ident"]};">{_escape_code_text(tok)}</span>')
        pos = m.end()
    if pos < len(raw):
        out.append(f'<span style="color:{sc["punct"]};">{_escape_code_text(raw[pos:])}</span>')
    return "".join(out) or "&nbsp;"


_INLINE_CODE_RE = re.compile(r"`([^`]+)`")
_MD_LINK_RE = re.compile(r"\[([^\]]+)\]\(([^)]+)\)")
_MD_BOLD_RE = re.compile(r"\*\*([^*]+)\*\*")
_MD_ITALIC_RE = re.compile(r"(?<!\*)\*([^*]+)\*(?!\*)")
_MD_HEADING_RE = re.compile(r"^(#{1,4})\s+(.+?)\s*#*$")
_MD_UL_RE = re.compile(r"^(\s*)[-*+]\s+(.+)$")
_MD_OL_RE = re.compile(r"^(\s*)(\d+)\.\s+(.+)$")
_MD_TABLE_SEP_RE = re.compile(r"^\|?[\s:|-]+\|[\s:|-]*$")


def render_inline_markdown(text: str, is_dark: bool, mono_font: str) -> str:
    pal = DARK_PALETTE if is_dark else LIGHT_PALETTE
    placeholders: list[str] = []

    def _stash_code(m: re.Match[str]) -> str:
        code_html = (
            f'<span style="font-family:\'{html.escape(mono_font)}\',monospace;'
            f'color:{pal["inlineCodeFg"]};background-color:{pal["inlineCodeBg"]};">'
            f"&nbsp;{html.escape(m.group(1))}&nbsp;</span>"
        )
        idx = len(placeholders)
        placeholders.append(code_html)
        return f"\x00CODE{idx}\x00"

    def _stash_link(m: re.Match[str]) -> str:
        label = html.escape(m.group(1))
        link_html = f'<span style="color:{pal["goldText"]};text-decoration:underline;">{label}</span>'
        idx = len(placeholders)
        placeholders.append(link_html)
        return f"\x00CODE{idx}\x00"

    work = _INLINE_CODE_RE.sub(_stash_code, text)
    work = _MD_LINK_RE.sub(_stash_link, work)
    work = html.escape(work)
    work = _MD_BOLD_RE.sub(
        lambda m: f'<b style="color:{pal["textPrimary"]};">{m.group(1)}</b>',
        work,
    )
    work = _MD_ITALIC_RE.sub(r"<i>\1</i>", work)

    for idx, snippet in enumerate(placeholders):
        work = work.replace(f"\x00CODE{idx}\x00", snippet)
    return work


def parse_markdown_blocks(text: str, is_dark: bool, mono_font: str, max_blocks: int = 200) -> list[dict]:
    """Parse Markdown into structured native QML blocks for crisp liquid-glass typography."""
    blocks: list[dict] = []
    lines = text.splitlines()
    i = 0
    n = len(lines)

    while i < n and len(blocks) < max_blocks:
        line = lines[i]
        stripped = line.strip()

        if not stripped:
            i += 1
            continue

        # Horizontal rule
        if stripped in ("---", "***", "___") or (len(stripped) >= 3 and set(stripped) <= {"-", " "} and stripped.count("-") >= 3):
            blocks.append({"type": "hr"})
            i += 1
            continue

        # Fenced code block
        if stripped.startswith("```"):
            raw_lang = stripped[3:].strip()
            lang_key = raw_lang.split()[0].lower() if raw_lang else ""
            lang_label = LANGUAGE_MAP.get(lang_key, raw_lang or "Code")
            i += 1
            code_lines: list[dict] = []
            line_num = 1
            while i < n and not lines[i].strip().startswith("```"):
                if line_num <= 80:
                    code_lines.append({
                        "num": str(line_num),
                        "html": highlight_code_line(lines[i], lang_label, is_dark=is_dark),
                    })
                line_num += 1
                i += 1
            if i < n and lines[i].strip().startswith("```"):
                i += 1
            blocks.append({
                "type": "code",
                "lang": lang_label,
                "lines": code_lines,
            })
            continue

        # Heading
        hm = _MD_HEADING_RE.match(stripped)
        if hm:
            level = len(hm.group(1))
            blocks.append({
                "type": "heading",
                "level": level,
                "html": render_inline_markdown(hm.group(2).strip(), is_dark, mono_font),
            })
            i += 1
            continue

        # Blockquote / Callout
        if stripped.startswith(">"):
            quote_lines: list[str] = []
            while i < n and lines[i].strip().startswith(">"):
                q_body = lines[i].strip()[1:].strip()
                if q_body:
                    quote_lines.append(render_inline_markdown(q_body, is_dark, mono_font))
                i += 1
            if quote_lines:
                blocks.append({
                    "type": "callout",
                    "lines": quote_lines,
                })
            continue

        # Markdown Table
        if stripped.startswith("|") and i + 1 < n and _MD_TABLE_SEP_RE.match(lines[i + 1].strip()):
            header_cells = [c.strip() for c in stripped.strip("|").split("|")]
            headers = [render_inline_markdown(c, is_dark, mono_font) for c in header_cells]
            i += 2
            rows: list[list[str]] = []
            while i < n and lines[i].strip().startswith("|"):
                raw_cells = [c.strip() for c in lines[i].strip().strip("|").split("|")]
                while len(raw_cells) < len(headers):
                    raw_cells.append("")
                rows.append([render_inline_markdown(c, is_dark, mono_font) for c in raw_cells[: len(headers)]])
                i += 1
            blocks.append({
                "type": "table",
                "headers": headers,
                "rows": rows[:18],
            })
            continue

        # Bullet / Ordered list
        if _MD_UL_RE.match(line) or _MD_OL_RE.match(line):
            items: list[dict] = []
            while i < n:
                cur = lines[i]
                ulm = _MD_UL_RE.match(cur)
                olm = _MD_OL_RE.match(cur)
                if ulm:
                    indent = 1 if len(ulm.group(1)) >= 2 else 0
                    items.append({
                        "marker": "◦" if indent else "•",
                        "indent": indent,
                        "html": render_inline_markdown(ulm.group(2).strip(), is_dark, mono_font),
                    })
                    i += 1
                elif olm:
                    indent = 1 if len(olm.group(1)) >= 2 else 0
                    items.append({
                        "marker": f"{olm.group(2)}.",
                        "indent": indent,
                        "html": render_inline_markdown(olm.group(3).strip(), is_dark, mono_font),
                    })
                    i += 1
                else:
                    break
            blocks.append({
                "type": "list",
                "items": items,
            })
            continue

        # Regular paragraph (merge consecutive non-special lines)
        para_parts: list[str] = []
        while i < n:
            cur = lines[i]
            cs = cur.strip()
            if (
                not cs
                or cs.startswith(("#", ">", "```", "|"))
                or cs in ("---", "***", "___")
                or _MD_UL_RE.match(cur)
                or _MD_OL_RE.match(cur)
            ):
                break
            para_parts.append(cs)
            i += 1
        if para_parts:
            blocks.append({
                "type": "paragraph",
                "html": render_inline_markdown(" ".join(para_parts), is_dark, mono_font),
            })

    return blocks


def _probe_media_ffprobe(path: Path) -> dict[str, str]:
    """Query media metadata via `ffprobe` when installed."""
    ffprobe_bin = shutil.which("ffprobe")
    if not ffprobe_bin:
        return {}
    try:
        proc = subprocess.run(
            [
                ffprobe_bin,
                "-v",
                "quiet",
                "-print_format",
                "json",
                "-show_format",
                "-show_streams",
                str(path),
            ],
            capture_output=True,
            text=True,
            timeout=2.5,
            check=False,
        )
        if proc.returncode != 0 or not proc.stdout.strip():
            return {}
        data = json.loads(proc.stdout)
    except (OSError, subprocess.SubprocessError, json.JSONDecodeError):
        return {}

    meta: dict[str, str] = {}
    fmt = data.get("format") or {}
    streams = data.get("streams") or []

    dur_raw = fmt.get("duration")
    if dur_raw is not None:
        try:
            meta["duration"] = format_duration(float(dur_raw))
        except (TypeError, ValueError):
            pass

    br_raw = fmt.get("bit_rate")
    if br_raw is not None:
        try:
            kbps = int(round(float(br_raw) / 1000.0))
            if kbps > 0:
                meta["bitrate"] = f"{kbps} kbps"
        except (TypeError, ValueError):
            pass

    codecs: list[str] = []
    for st in streams:
        cname = str(st.get("codec_name") or "").upper()
        if cname and cname not in codecs:
            codecs.append(cname)
        if st.get("codec_type") == "video" and "resolution" not in meta:
            w, h = st.get("width"), st.get("height")
            if w and h:
                meta["resolution"] = f"{w}×{h}"
        if st.get("codec_type") == "audio" and "sample_rate" not in meta:
            sr = st.get("sample_rate")
            if sr:
                try:
                    khz = float(sr) / 1000.0
                    meta["sample_rate"] = f"{khz:.1f} kHz"
                except (TypeError, ValueError):
                    pass

    if codecs:
        meta["codec"] = " / ".join(codecs[:2])
    return meta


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


class QuickLookBridge(QObject):
    """Qt/QML state controller for NukaOS Quick Look."""

    themeChanged = Signal()
    localeChanged = Signal()
    contentChanged = Signal()
    uiStateChanged = Signal()

    def __init__(
        self,
        target_path: Path,
        theme_override: str | None = None,
        lang_override: str | None = None,
        watch_config: bool = True,
        parent: QObject | None = None,
    ) -> None:
        super().__init__(parent)
        self._ui_font, self._mono_font = _resolve_fonts()
        self._theme_override = theme_override
        self._lang_override = lang_override
        self._is_dark: bool = _detect_theme_is_dark(theme_override)
        self._is_zh: bool = _detect_locale_is_zh(lang_override)

        self._temp_dir: Path | None = None
        self._light_icon_cache: dict[str, str] = {}
        atexit.register(self._cleanup_temp)

        self._target_path: Path = target_path.expanduser().resolve() if target_path else Path()
        self._preview_mode: str = "info"
        self._file_name: str = ""
        self._file_icon: str = "file"
        self._meta_chip: str = ""
        self._kind_label: str = ""
        self._size_display: str = ""
        self._modified_display: str = ""
        self._raw_text: str = ""
        self._code_language: str = "Plain Text"
        self._code_lines: list[dict] = []
        self._code_total_lines: int = 0
        self._code_truncated: bool = False
        self._md_blocks: list[dict] = []

        self._image_url: str = ""
        self._image_width: int = 0
        self._image_height: int = 0
        self._zoom_actual: bool = False

        self._pdf_available: bool = False
        self._pdf_page: int = 1
        self._pdf_page_count: int = 1
        self._pdf_page_url: str = ""
        self._pdf_cache: dict[int, str] = {}
        self._pdf_nonce: int = 0

        self._media_kind: str = "audio"
        self._media_rows: list[dict] = []
        self._folder_rows: list[dict] = []
        self._info_rows: list[dict] = []

        self._path_copied: bool = False
        self._copied_timer = QTimer(self)
        self._copied_timer.setSingleShot(True)
        self._copied_timer.setInterval(1600)
        self._copied_timer.timeout.connect(self._reset_copied)

        self._watcher: QFileSystemWatcher | None = None
        self._watch_debounce = QTimer(self)
        self._watch_debounce.setSingleShot(True)
        self._watch_debounce.setInterval(80)
        self._watch_debounce.timeout.connect(self._reload_runtime_config)
        if watch_config:
            self._setup_config_watcher()

        self.loadFile(str(self._target_path))

    def _ensure_temp_dir(self) -> Path:
        if self._temp_dir is None:
            self._temp_dir = Path(tempfile.mkdtemp(prefix="nuka-quicklook-"))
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
                self._rebuild_themed_content()
                self.themeChanged.emit()
                self.contentChanged.emit()
        if self._lang_override is None:
            new_zh = _detect_locale_is_zh(None)
            if new_zh != self._is_zh:
                self._is_zh = new_zh
                self._refresh_localized_meta()
                self.localeChanged.emit()
                self.contentChanged.emit()

    def _reset_copied(self) -> None:
        if self._path_copied:
            self._path_copied = False
            self.uiStateChanged.emit()

    def _tr(self, key: str) -> str:
        table = TRANSLATIONS["zh" if self._is_zh else "en"]
        return table.get(key, TRANSLATIONS["en"].get(key, key))

    def _palette(self) -> dict[str, str]:
        return DARK_PALETTE if self._is_dark else LIGHT_PALETTE

    def _rebuild_themed_content(self) -> None:
        if self._preview_mode == "markdown" and self._raw_text:
            self._md_blocks = parse_markdown_blocks(self._raw_text, self._is_dark, self._mono_font)
        elif self._preview_mode == "code" and self._raw_text:
            all_lines = self._raw_text.splitlines()
            self._code_lines = [
                {"num": str(idx + 1), "html": highlight_code_line(line, self._code_language, is_dark=self._is_dark)}
                for idx, line in enumerate(all_lines[:1500])
            ]

    def _refresh_localized_meta(self) -> None:
        if self._preview_mode == "code":
            self._meta_chip = f"{self._code_language} · {self._code_total_lines} {self._tr('lines')}"
        elif self._preview_mode == "markdown":
            self._meta_chip = f"Markdown · {self._size_display}"
        elif self._preview_mode == "image":
            ext_up = self._target_path.suffix.lstrip(".").upper() or "IMG"
            if self._image_width > 0 and self._image_height > 0:
                self._meta_chip = f"{ext_up} · {self._image_width}×{self._image_height}"
            else:
                self._meta_chip = f"{ext_up} · {self._size_display}"
        elif self._preview_mode == "pdf":
            if self._pdf_available and self._pdf_page_count > 0:
                self._meta_chip = f"PDF · {self._pdf_page_count} {self._tr('pages')}"
            else:
                self._meta_chip = f"PDF · {self._size_display}"
        elif self._preview_mode == "folder":
            cnt = len(self._folder_rows)
            word = self._tr("item") if cnt == 1 else self._tr("items")
            self._meta_chip = f"{self._tr('folder')} · {cnt} {word}"

    def _probe_pdf_page_count(self, path: Path) -> int:
        pdfinfo_bin = shutil.which("pdfinfo")
        if not pdfinfo_bin:
            return 1
        try:
            proc = subprocess.run(
                [pdfinfo_bin, str(path)],
                capture_output=True,
                text=True,
                timeout=2.0,
                check=False,
            )
            if proc.returncode == 0:
                m = re.search(r"^Pages:\s*(\d+)", proc.stdout, flags=re.MULTILINE)
                if m:
                    return max(1, int(m.group(1)))
        except (OSError, subprocess.SubprocessError, ValueError):
            pass
        return 1

    def _render_pdf_page(self, page_num: int) -> bool:
        if page_num in self._pdf_cache:
            self._pdf_page = page_num
            self._pdf_page_url = self._pdf_cache[page_num]
            return True
        pdftoppm_bin = shutil.which("pdftoppm")
        if not pdftoppm_bin:
            return False
        tmp_dir = self._ensure_temp_dir()
        prefix = tmp_dir / f"pdf_{self._pdf_nonce}_page_{page_num}"
        out_png = tmp_dir / f"pdf_{self._pdf_nonce}_page_{page_num}.png"
        try:
            proc = subprocess.run(
                [
                    pdftoppm_bin,
                    "-png",
                    "-r",
                    "150",
                    "-f",
                    str(page_num),
                    "-l",
                    str(page_num),
                    "-singlefile",
                    str(self._target_path),
                    str(prefix),
                ],
                capture_output=True,
                timeout=8.0,
                check=False,
            )
            if proc.returncode == 0 and out_png.is_file():
                url = QUrl.fromLocalFile(str(out_png)).toString()
                self._pdf_cache[page_num] = url
                self._pdf_page = page_num
                self._pdf_page_url = url
                return True
        except (OSError, subprocess.SubprocessError):
            pass
        return False

    @Slot(str)
    def loadFile(self, path_str: str) -> None:
        self._target_path = Path(path_str).expanduser().resolve() if path_str else Path()
        self._raw_text = ""
        self._code_lines = []
        self._code_total_lines = 0
        self._code_truncated = False
        self._md_blocks = []
        self._image_url = ""
        self._image_width = 0
        self._image_height = 0
        self._zoom_actual = False
        self._pdf_available = False
        self._pdf_page = 1
        self._pdf_page_count = 1
        self._pdf_page_url = ""
        self._pdf_cache.clear()
        self._pdf_nonce += 1
        if self._temp_dir is not None and self._temp_dir.is_dir():
            for stale_pdf in self._temp_dir.glob("pdf_*.png"):
                try:
                    stale_pdf.unlink()
                except OSError:
                    pass
        self._media_rows = []
        self._folder_rows = []
        self._info_rows = []

        p = self._target_path
        self._file_name = p.name or str(p)

        if not p.exists():
            self._preview_mode = "info"
            self._file_icon = "file"
            self._meta_chip = self._tr("not_found")
            self._info_rows = [{"label": self._tr("location"), "value": str(p)}]
            self.contentChanged.emit()
            return

        st = None
        try:
            st = p.stat()
            size_bytes = 0 if p.is_dir() else int(st.st_size)
            self._size_display = format_bytes(size_bytes)
            self._modified_display = format_mtime(int(st.st_mtime))
        except OSError:
            self._size_display = "—"
            self._modified_display = "—"

        # Directory preview
        if p.is_dir():
            self._preview_mode = "folder"
            self._file_icon = "folder"
            rows: list[dict] = []
            try:
                with os.scandir(p) as it:
                    visible = [e for e in it if not e.name.startswith(".")]
                entries = sorted(
                    visible,
                    key=lambda e: (not e.is_dir(follow_symlinks=False), e.name.lower()),
                )
                for entry in entries[:80]:
                    try:
                        est = entry.stat(follow_symlinks=False)
                        is_d = entry.is_dir(follow_symlinks=True)
                        sz = "—" if is_d else format_bytes(int(est.st_size))
                    except OSError:
                        is_d = False
                        sz = "—"
                    rows.append({
                        "name": entry.name,
                        "isDir": is_d,
                        "size": sz,
                    })
            except OSError:
                pass
            self._folder_rows = rows
            self._refresh_localized_meta()
            self.contentChanged.emit()
            return

        # Guard against non-regular files (FIFOs, sockets, block/char devices) that can hang open()/read()
        if st is not None and not stat.S_ISREG(st.st_mode):
            self._preview_mode = "info"
            self._file_icon = "file"
            self._meta_chip = "Special"
            self._info_rows = [
                {"label": self._tr("format"), "value": "Special device / pipe"},
                {"label": self._tr("location"), "value": str(p.parent)},
            ]
            self.contentChanged.emit()
            return

        ext = p.suffix.lstrip(".").lower()

        # 1. Image preview
        if ext in IMAGE_EXTS:
            self._preview_mode = "image"
            self._file_icon = "file-image"
            self._image_url = QUrl.fromLocalFile(str(p)).toString()
            reader = QImageReader(str(p))
            reader.setAutoTransform(True)
            img_size = reader.size()
            if img_size.isValid() and not img_size.isEmpty():
                self._image_width = img_size.width()
                self._image_height = img_size.height()
            self._refresh_localized_meta()
            self.contentChanged.emit()
            return

        # 2. Markdown preview
        if ext in MARKDOWN_EXTS:
            self._preview_mode = "markdown"
            self._file_icon = "file-markdown"
            try:
                with p.open("rb") as fh:
                    self._raw_text = fh.read(262144).decode("utf-8", errors="replace")
            except OSError as exc:
                self._raw_text = f"Unable to read file: {exc}"
            self._md_blocks = parse_markdown_blocks(self._raw_text, self._is_dark, self._mono_font)
            self._refresh_localized_meta()
            self.contentChanged.emit()
            return

        # 3. PDF preview
        if ext in PDF_EXTS:
            self._preview_mode = "pdf"
            self._file_icon = "file-pdf"
            self._pdf_page_count = self._probe_pdf_page_count(p)
            self._pdf_available = self._render_pdf_page(1)
            self._info_rows = [
                {"label": self._tr("format"), "value": "PDF Document"},
                {"label": self._tr("size"), "value": self._size_display},
                {"label": self._tr("modified"), "value": self._modified_display},
            ]
            self._refresh_localized_meta()
            self.contentChanged.emit()
            return

        # 4. Audio / Video preview
        if ext in AUDIO_EXTS or ext in VIDEO_EXTS:
            self._preview_mode = "media"
            self._media_kind = "video" if ext in VIDEO_EXTS else "audio"
            self._file_icon = "file-video" if self._media_kind == "video" else "file-audio"
            ext_up = ext.upper()
            probe = _probe_media_ffprobe(p)
            if "duration" in probe:
                self._meta_chip = f"{ext_up} · {probe['duration']}"
            else:
                self._meta_chip = f"{ext_up} · {self._size_display}"
            rows = []
            if "duration" in probe:
                rows.append({"label": self._tr("duration"), "value": probe["duration"]})
            if "codec" in probe:
                rows.append({"label": self._tr("codec"), "value": probe["codec"]})
            if "resolution" in probe:
                rows.append({"label": self._tr("resolution"), "value": probe["resolution"]})
            if "bitrate" in probe:
                rows.append({"label": self._tr("bitrate"), "value": probe["bitrate"]})
            if "sample_rate" in probe:
                rows.append({"label": self._tr("sample_rate"), "value": probe["sample_rate"]})
            rows.append({"label": self._tr("size"), "value": self._size_display})
            rows.append({"label": self._tr("modified"), "value": self._modified_display})
            self._media_rows = rows
            self.contentChanged.emit()
            return

        # 5. Code / Config / Text vs Binary
        try:
            with p.open("rb") as fh:
                raw_buf = fh.read(262144)
        except OSError as exc:
            self._preview_mode = "info"
            self._file_icon = "file"
            self._meta_chip = self._size_display
            self._info_rows = [{"label": "Error", "value": str(exc)}]
            self.contentChanged.emit()
            return

        if b"\x00" in raw_buf:
            self._preview_mode = "info"
            self._file_icon = "file"
            ext_up = ext.upper() if ext else self._tr("binary")
            self._meta_chip = f"{ext_up} · {self._size_display}"
            self._info_rows = [
                {"label": self._tr("format"), "value": ext_up},
                {"label": self._tr("size"), "value": self._size_display},
                {"label": self._tr("modified"), "value": self._modified_display},
                {"label": self._tr("location"), "value": str(p.parent)},
            ]
            self.contentChanged.emit()
            return

        self._preview_mode = "code"
        self._file_icon = "file-code" if ext in LANGUAGE_MAP and ext not in ("txt", "log") else "file-markdown"
        self._code_language = LANGUAGE_MAP.get(ext, ext.upper() if ext else "Plain Text")
        self._raw_text = raw_buf.decode("utf-8", errors="replace")
        all_lines = self._raw_text.splitlines()
        self._code_total_lines = len(all_lines)
        self._code_truncated = self._code_total_lines > 1500
        self._code_lines = [
            {"num": str(idx + 1), "html": highlight_code_line(line, self._code_language, is_dark=self._is_dark)}
            for idx, line in enumerate(all_lines[:1500])
        ]
        self._refresh_localized_meta()
        self.contentChanged.emit()

    # ── Theme & Locale Properties ───────────────────────────────────────────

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
            self._rebuild_themed_content()
            self.themeChanged.emit()
            self.contentChanged.emit()

    @Slot(str)
    def setLanguage(self, lang: str) -> None:
        new_zh = str(lang).strip().lower().startswith("zh")
        if new_zh != self._is_zh:
            self._is_zh = new_zh
            self._refresh_localized_meta()
            self.localeChanged.emit()
            self.contentChanged.emit()

    @Slot(str, result=str)
    @Slot(str, str, result=str)
    def iconUrl(self, name: str, _theme_key: str = "") -> str:
        if name in ("sparkle", "play"):
            themed = ICONS_DIR / f"{name}-{'dark' if self._is_dark else 'light'}.svg"
            if themed.exists():
                return QUrl.fromLocalFile(str(themed)).toString()
        p = ICONS_DIR / f"{name}.svg"
        if not p.exists():
            p = ICONS_DIR / "file.svg"
            name = "file"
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

    # ── Content Properties ──────────────────────────────────────────────────

    @Property(str, notify=contentChanged)
    def previewMode(self) -> str:
        return self._preview_mode

    @Property(str, notify=contentChanged)
    def fileName(self) -> str:
        return self._file_name

    @Property(str, notify=contentChanged)
    def filePath(self) -> str:
        return str(self._target_path)

    @Property(str, notify=contentChanged)
    def fileIcon(self) -> str:
        return self._file_icon

    @Property(str, notify=contentChanged)
    def metaChip(self) -> str:
        return self._meta_chip

    @Property(str, notify=contentChanged)
    def sizeDisplay(self) -> str:
        return self._size_display

    @Property("QVariantList", notify=contentChanged)
    def markdownBlocks(self) -> list[dict]:
        return self._md_blocks

    @Property("QVariantList", notify=contentChanged)
    def codeLines(self) -> list[dict]:
        return self._code_lines

    @Property(str, notify=contentChanged)
    def codeLanguage(self) -> str:
        return self._code_language

    @Property(bool, notify=contentChanged)
    def codeTruncated(self) -> bool:
        return self._code_truncated

    @Property(str, notify=contentChanged)
    def imageUrl(self) -> str:
        return self._image_url

    @Property(int, notify=contentChanged)
    def imageWidth(self) -> int:
        return self._image_width

    @Property(int, notify=contentChanged)
    def imageHeight(self) -> int:
        return self._image_height

    @Property(bool, notify=uiStateChanged)
    def zoomActual(self) -> bool:
        return self._zoom_actual

    @Property(bool, notify=contentChanged)
    def pdfAvailable(self) -> bool:
        return self._pdf_available

    @Property(int, notify=contentChanged)
    def pdfPage(self) -> int:
        return self._pdf_page

    @Property(int, notify=contentChanged)
    def pdfPageCount(self) -> int:
        return self._pdf_page_count

    @Property(str, notify=contentChanged)
    def pdfPageUrl(self) -> str:
        return self._pdf_page_url

    @Property(str, notify=contentChanged)
    def mediaKind(self) -> str:
        return self._media_kind

    @Property("QVariantList", notify=contentChanged)
    def mediaRows(self) -> list[dict]:
        return self._media_rows

    @Property("QVariantList", notify=contentChanged)
    def folderRows(self) -> list[dict]:
        return self._folder_rows

    @Property("QVariantList", notify=contentChanged)
    def infoRows(self) -> list[dict]:
        return self._info_rows

    @Property(bool, notify=uiStateChanged)
    def pathCopied(self) -> bool:
        return self._path_copied

    # ── Interactive Actions ─────────────────────────────────────────────────

    @Slot()
    def toggleZoom(self) -> None:
        self._zoom_actual = not self._zoom_actual
        self.uiStateChanged.emit()

    @Slot()
    def pdfPrevPage(self) -> None:
        if self._preview_mode != "pdf" or not self._pdf_available:
            return
        if self._pdf_page > 1 and self._render_pdf_page(self._pdf_page - 1):
            self.contentChanged.emit()

    @Slot()
    def pdfNextPage(self) -> None:
        if self._preview_mode != "pdf" or not self._pdf_available:
            return
        nxt = self._pdf_page + 1
        if nxt <= self._pdf_page_count and self._render_pdf_page(nxt):
            self.contentChanged.emit()

    @Slot()
    def openExternal(self) -> None:
        if not self._target_path.exists():
            return
        try:
            if os.name == "nt":
                os.startfile(str(self._target_path))  # type: ignore[attr-defined]
            elif shutil.which("xdg-open"):
                subprocess.Popen(
                    ["xdg-open", str(self._target_path)],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    start_new_session=True,
                )
        except OSError:
            pass

    @Slot()
    def copyPath(self) -> None:
        text = str(self._target_path)
        cb = QGuiApplication.clipboard()
        if cb is not None:
            cb.setText(text)
        if os.name == "posix" and shutil.which("wl-copy"):
            try:
                subprocess.Popen(
                    ["wl-copy", "--", text],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    start_new_session=True,
                )
            except OSError:
                pass
        self._path_copied = True
        self.uiStateChanged.emit()
        self._copied_timer.start()

    @Slot()
    def askAi(self) -> None:
        cmd_base = _find_ai_drawer_cmd()
        if not cmd_base:
            return
        cmd = [*cmd_base, "--file", str(self._target_path)]
        try:
            kwargs: dict = {"stdout": subprocess.DEVNULL, "stderr": subprocess.DEVNULL}
            if os.name == "posix":
                kwargs["start_new_session"] = True
            subprocess.Popen(cmd, **kwargs)
        except OSError:
            pass

    @Slot()
    def closeWindow(self) -> None:
        app = QGuiApplication.instance()
        if app is not None:
            app.quit()


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="NukaOS System-Wide Quick Look")
    parser.add_argument("filepath", help="Path to the file or directory to preview")
    parser.add_argument("--theme", choices=["dark", "light"], default=None, help="Override theme polarity")
    parser.add_argument("--lang", default=None, help="Override UI language (en|zh)")
    parser.add_argument("--standalone", action="store_true", help="Bypass nuka-overlayd and launch standalone")
    args, qt_args = parser.parse_known_args(argv)

    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")
    app = QGuiApplication([sys.argv[0], *qt_args])
    app.setApplicationName("nuka-quicklook")
    app.setDesktopFileName("nuka-quicklook")
    app.setOrganizationName("NukaOS")

    bridge = QuickLookBridge(
        target_path=Path(args.filepath),
        theme_override=args.theme,
        lang_override=args.lang,
    )
    app.setFont(QFont(bridge.uiFont, 10))

    engine = QQmlApplicationEngine()
    engine.rootContext().setContextProperty("ql", bridge)
    engine.load(QUrl.fromLocalFile(str(SCRIPT_DIR / "qml" / "Main.qml")))
    if not engine.rootObjects():
        return 1
    return app.exec()


if __name__ == "__main__":
    sys.exit(main())
