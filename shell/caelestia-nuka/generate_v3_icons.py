#!/usr/bin/env python3
"""Unified NukaOS v3.0 Architectural Icon System Generator.

Draws EVERY icon in `shell/caelestia-nuka/icons/` under ONE strict geometric grid:
  - Canvas: viewBox="0 0 24 24"
  - Strict optical bounding box: 16x16 centered [4..20] so every Top Bar, Island,
    Control Center, and Dock glyph carries identical visual weight and height.
  - Stroke: uniform 1.8px round-cap, round-join monochrome architectural linework.
"""

from __future__ import annotations

from pathlib import Path

SHELL_ICONS = Path(__file__).resolve().parent / "icons"
APP_ICONS = Path(__file__).resolve().parent.parent.parent / "assets" / "icons" / "apps"

# Palette tokens strictly aligned with AGENTS.md Section 2.1
DARK_FG = "#EAEAF0"
LIGHT_FG = "#1E1E26"
SAGE_DARK = "#52C07A"
SAGE_LIGHT = "#2E8550"
SLATE_DARK = "#6E9EF5"
SLATE_LIGHT = "#3B6BC4"
GOLD_DARK = "#D4AF37"
GOLD_LIGHT = "#9C7614"

# All glyphs optically balanced inside [4..20] x [4..20]
GLYPHS: dict[str, str] = {
    # --- Group A: Live Telemetry Icons ---
    "router": (
        '<rect x="4" y="13.5" width="16" height="5.5" rx="1.8"/>'
        '<path d="M8.5 10.2a5 5 0 0 1 7 0"/>'
        '<path d="M6.2 7.6a8.2 8.2 0 0 1 11.6 0"/>'
        '<circle cx="7.8" cy="16.25" r="0.85" fill="{c}" stroke="none"/>'
        '<line x1="12" y1="16.25" x2="16.2" y2="16.25"/>'
    ),
    "server": (
        '<rect x="4.5" y="4.5" width="15" height="6" rx="1.8"/>'
        '<rect x="4.5" y="13.5" width="15" height="6" rx="1.8"/>'
        '<circle cx="8" cy="7.5" r="0.9" fill="{c}" stroke="none"/>'
        '<circle cx="8" cy="16.5" r="0.9" fill="{c}" stroke="none"/>'
        '<line x1="12" y1="7.5" x2="16.2" y2="7.5"/>'
        '<line x1="12" y1="16.5" x2="16.2" y2="16.5"/>'
    ),
    "activity": (
        '<polyline points="3.8 12.5 7.4 12.5 9.8 6 14.2 18 16.6 12.5 20.2 12.5"/>'
    ),
    # --- Group B: Workstation Tool Popovers ---
    "kanban": (
        '<rect x="4.5" y="4.5" width="15" height="15" rx="2.4"/>'
        '<line x1="9.5" y1="8" x2="9.5" y2="16"/>'
        '<line x1="14.5" y1="8" x2="14.5" y2="13"/>'
    ),
    "wallpaper": (
        '<rect x="4.5" y="4.5" width="15" height="15" rx="2.4"/>'
        '<circle cx="9.2" cy="9.2" r="1.2" fill="{c}" stroke="none"/>'
        '<path d="M5.2 16.5l4.1-4.1 2.9 2.9 2.1-2.1 4.5 4.2"/>'
    ),
    # --- Group C: Core OS System Tray ---
    "wifi": (
        '<path d="M4.6 9.8a10.6 10.6 0 0 1 14.8 0"/>'
        '<path d="M7.5 13a6.5 6.5 0 0 1 9 0"/>'
        '<circle cx="12" cy="16.8" r="1.15" fill="{c}" stroke="none"/>'
    ),
    "volume": (
        '<polygon points="4.8 9.8 8.4 9.8 12.6 6.2 12.6 17.8 8.4 14.2 4.8 14.2"/>'
        '<path d="M15.8 9.2a4.2 4.2 0 0 1 0 5.6"/>'
        '<path d="M18.3 7.0a7.2 7.2 0 0 1 0 10.0"/>'
    ),
    "volume-mute": (
        '<polygon points="4.8 9.8 8.4 9.8 12.6 6.2 12.6 17.8 8.4 14.2 4.8 14.2"/>'
        '<line x1="15.8" y1="9.6" x2="19.8" y2="14.4"/>'
        '<line x1="19.8" y1="9.6" x2="15.8" y2="14.4"/>'
    ),
    "battery": (
        '<rect x="4" y="7.5" width="13.8" height="9" rx="2"/>'
        '<line x1="20" y1="10.2" x2="20" y2="13.8"/>'
        '<rect x="6.6" y="10" width="7.2" height="4" rx="0.8" fill="{c}" stroke="none"/>'
    ),
    "bell": (
        '<path d="M17.5 14.8c-1.1-1.1-1.6-2.5-1.6-4.4a3.9 3.9 0 0 0-7.8 0c0 1.9-.5 3.3-1.6 4.4h11z"/>'
        '<path d="M10.4 18.0a1.8 1.8 0 0 0 3.2 0"/>'
    ),
    "bell-off": (
        '<path d="M16.8 15.2H6.5c1.1-1.1 1.6-2.4 1.6-4.2 0-.6.1-1.2.3-1.7"/>'
        '<path d="M10.6 6.7a3.9 3.9 0 0 1 5.3 3.7c0 1.0.2 1.9.5 2.7"/>'
        '<path d="M10.4 18.0a1.8 1.8 0 0 0 3.2 0"/>'
        '<line x1="4.8" y1="4.8" x2="19.2" y2="19.2"/>'
    ),
    "theme-sun": (
        '<circle cx="12" cy="12" r="3.4"/>'
        '<line x1="12" y1="4.5" x2="12" y2="6.3"/>'
        '<line x1="12" y1="17.7" x2="12" y2="19.5"/>'
        '<line x1="4.5" y1="12" x2="6.3" y2="12"/>'
        '<line x1="17.7" y1="12" x2="19.5" y2="12"/>'
        '<line x1="6.7" y1="6.7" x2="8.0" y2="8.0"/>'
        '<line x1="16.0" y1="16.0" x2="17.3" y2="17.3"/>'
        '<line x1="17.3" y1="6.7" x2="16.0" y2="8.0"/>'
        '<line x1="8.0" y1="16.0" x2="6.7" y2="17.3"/>'
    ),
    "theme-moon": (
        '<path d="M18.2 13.6A6.4 6.4 0 0 1 10.4 5.8a6.5 6.5 0 1 0 7.8 7.8z"/>'
    ),
    # --- Control Center & System Icons ---
    "bluetooth": (
        '<polyline points="7.5 8 16.5 16 12 19.5 12 4.5 16.5 8 7.5 16"/>'
    ),
    "brightness": (
        '<circle cx="12" cy="12" r="3.6"/>'
        '<line x1="12" y1="4.5" x2="12" y2="6.2"/>'
        '<line x1="12" y1="17.8" x2="12" y2="19.5"/>'
        '<line x1="4.5" y1="12" x2="6.2" y2="12"/>'
        '<line x1="17.8" y1="12" x2="19.5" y2="12"/>'
    ),
    "dnd": (
        '<circle cx="12" cy="12" r="7.2"/>'
        '<line x1="8.5" y1="12" x2="15.5" y2="12"/>'
    ),
    "gauge": (
        '<path d="M5.6 16.6a7.2 7.2 0 1 1 12.8 0"/>'
        '<line x1="12" y1="13" x2="15.4" y2="9.6"/>'
        '<circle cx="12" cy="13.2" r="1.1" fill="{c}" stroke="none"/>'
    ),
    "mcp-chip": (
        '<rect x="7" y="7" width="10" height="10" rx="2"/>'
        '<rect x="10.2" y="10.2" width="3.6" height="3.6" rx="0.6" fill="{c}" stroke="none"/>'
        '<line x1="9.5" y1="4.5" x2="9.5" y2="7"/><line x1="14.5" y1="4.5" x2="14.5" y2="7"/>'
        '<line x1="9.5" y1="17" x2="9.5" y2="19.5"/><line x1="14.5" y1="17" x2="14.5" y2="19.5"/>'
        '<line x1="4.5" y1="9.5" x2="7" y2="9.5"/><line x1="4.5" y1="14.5" x2="7" y2="14.5"/>'
        '<line x1="17" y1="9.5" x2="19.5" y2="9.5"/><line x1="17" y1="14.5" x2="19.5" y2="14.5"/>'
    ),
    "sparkles": (
        '<path d="M12 4.5l1.6 4.9L18.5 11l-4.9 1.6L12 17.5l-1.6-4.9L5.5 11l4.9-1.6z"/>'
    ),
    # --- Media Island, Dock & Utilities ---
    "music": (
        '<path d="M9.5 16.8V6.2l9-1.5v10.5"/>'
        '<circle cx="7.2" cy="16.8" r="2.3"/>'
        '<circle cx="16.2" cy="15.2" r="2.3"/>'
    ),
    "play": '<polygon points="7.5,5.5 18.5,12 7.5,18.5" fill="{c}" stroke="none"/>',
    "pause": (
        '<rect x="6.8" y="5.5" width="3.6" height="13" rx="1" fill="{c}" stroke="none"/>'
        '<rect x="13.6" y="5.5" width="3.6" height="13" rx="1" fill="{c}" stroke="none"/>'
    ),
    "prev": (
        '<polygon points="18,18.2 9.2,12 18,5.8" fill="{c}" stroke="none"/>'
        '<line x1="6" y1="6" x2="6" y2="18"/>'
    ),
    "next": (
        '<polygon points="6,5.8 14.8,12 6,18.2" fill="{c}" stroke="none"/>'
        '<line x1="18" y1="6" x2="18" y2="18"/>'
    ),
    "shuffle": (
        '<polyline points="15.5 5 19.5 5 19.5 9"/>'
        '<line x1="5" y1="19" x2="19.5" y2="5"/>'
        '<polyline points="19.5 15 19.5 19 15.5 19"/>'
        '<line x1="14.5" y1="14" x2="19.5" y2="19"/>'
        '<line x1="5" y1="5" x2="9.5" y2="9.5"/>'
    ),
    "camera": (
        '<path d="M19.5 17.8a1.8 1.8 0 0 1-1.8 1.7H6.3a1.8 1.8 0 0 1-1.8-1.7V9.4a1.8 1.8 0 0 1 1.8-1.8h2.2l1.3-2h4.4l1.3 2h2.2a1.8 1.8 0 0 1 1.8 1.8z"/>'
        '<circle cx="12" cy="13.2" r="3.1"/>'
    ),
    "grid": (
        '<rect x="4.8" y="4.8" width="5.8" height="5.8" rx="1.4"/>'
        '<rect x="13.4" y="4.8" width="5.8" height="5.8" rx="1.4"/>'
        '<rect x="4.8" y="13.4" width="5.8" height="5.8" rx="1.4"/>'
        '<rect x="13.4" y="13.4" width="5.8" height="5.8" rx="1.4"/>'
    ),
    "folder": (
        '<path d="M4.5 7.4A1.9 1.9 0 0 1 6.4 5.5h3.5l1.6 1.8h6.1a1.9 1.9 0 0 1 1.9 1.9v7.4a1.9 1.9 0 0 1-1.9 1.9H6.4a1.9 1.9 0 0 1-1.9-1.9z"/>'
    ),
    "terminal": (
        '<rect x="4.5" y="5.2" width="15" height="13.6" rx="2.2"/>'
        '<polyline points="7.8 9.6 10.6 12 7.8 14.4"/>'
        '<line x1="12.6" y1="14.4" x2="16.2" y2="14.4"/>'
    ),
    "globe": (
        '<circle cx="12" cy="12" r="7.5"/>'
        '<line x1="4.5" y1="12" x2="19.5" y2="12"/>'
        '<path d="M12 4.5a11.5 11.5 0 0 1 0 15M12 4.5a11.5 11.5 0 0 0 0 15"/>'
    ),
    "mail": (
        '<rect x="4.5" y="6" width="15" height="12" rx="2.1"/>'
        '<polyline points="5.2 7.4 12 12.8 18.8 7.4"/>'
    ),
    "sliders": (
        '<line x1="5" y1="8.2" x2="19" y2="8.2"/><circle cx="9.2" cy="8.2" r="1.9" fill="{c}" stroke="none"/>'
        '<line x1="5" y1="15.8" x2="19" y2="15.8"/><circle cx="14.8" cy="15.8" r="1.9" fill="{c}" stroke="none"/>'
    ),
    "refresh": (
        '<path d="M19.2 12a7.2 7.2 0 1 1-2.1-5.1"/>'
        '<polyline points="19.2 4.8 19.2 9.2 14.8 9.2"/>'
    ),
    "plus": (
        '<line x1="12" y1="6" x2="12" y2="18"/><line x1="6" y1="12" x2="18" y2="12"/>'
    ),
    "github": (
        '<path d="M9.6 18.2c-3.6 1.1-3.6-2.1-5-2.5m10 4.1v-2.9c0-.8.1-1.2-.4-1.7 2.4-.3 4.6-1.2 4.6-5a3.9 3.9 0 0 0-1.1-2.7 3.5 3.5 0 0 0-.1-2.6s-.9-.3-2.9 1.1a10.2 10.2 0 0 0-5.2 0C7.5 4.6 6.6 4.9 6.6 4.9a3.5 3.5 0 0 0-.1 2.6 3.9 3.9 0 0 0-1.1 2.7c0 3.8 2.2 4.7 4.6 5-.5.5-.5 1-.4 1.7v2.9"/>'
    ),
    "gitlab": (
        '<path d="M20 13.8L12 19.8 4 13.8a.7.7 0 0 1-.25-.78l1-3.1 2-6.1a.35.35 0 0 1 .67 0l2 6.1h5.16l2-6.1a.35.35 0 0 1 .67 0l2 6.1 1 3.1a.7.7 0 0 1-.25.78z"/>'
    ),
    "puzzle": (
        '<path d="M18.2 12.8a1.8 1.8 0 0 0-1.6 1.8v2.4a1.3 1.3 0 0 1-1.3 1.3h-2.4a1.8 1.8 0 1 1-3.6 0H6.9a1.3 1.3 0 0 1-1.3-1.3v-2.4a1.8 1.8 0 1 1 0-3.6V8.6a1.3 1.3 0 0 1 1.3-1.3h2.4a1.8 1.8 0 1 1 3.6 0h2.4a1.3 1.3 0 0 1 1.3 1.3V11a1.8 1.8 0 0 0 1.6 1.8z"/>'
    ),
    "record": (
        '<circle cx="12" cy="12" r="7.2"/>'
        '<circle cx="12" cy="12" r="3.2" fill="#D95B5B" stroke="none"/>'
    ),
    "star": (
        '<polygon points="12 4.6 14.3 9.2 19.4 9.9 15.7 13.5 16.6 18.6 12 16.2 7.4 18.6 8.3 13.5 4.6 9.9 9.7 9.2 12 4.6"/>'
    ),
    "search": (
        '<circle cx="10.8" cy="10.8" r="5.6"/>'
        '<line x1="15.0" y1="15.0" x2="19.2" y2="19.2"/>'
    ),
}

ACCENT_VARIANTS: list[tuple[str, str, str, str]] = [
    ("router", "sage", SAGE_DARK, SAGE_LIGHT),
    ("wifi", "sage", SAGE_DARK, SAGE_LIGHT),
    ("mcp-chip", "sage", SAGE_DARK, SAGE_LIGHT),
    ("bluetooth", "slate", SLATE_DARK, SLATE_LIGHT),
    ("gauge", "slate", SLATE_DARK, SLATE_LIGHT),
    ("sparkles", "slate", SLATE_DARK, SLATE_LIGHT),
    ("dnd", "gold", GOLD_DARK, GOLD_LIGHT),
    ("theme-moon", "gold", GOLD_DARK, GOLD_LIGHT),
    ("theme-sun", "gold", GOLD_DARK, GOLD_LIGHT),
]


def _wrap(body: str, color: str) -> str:
    inner = body.replace("{c}", color)
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" '
        f'fill="none" stroke="{color}" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
        f"{inner}</svg>\n"
    )


def main() -> int:
    SHELL_ICONS.mkdir(parents=True, exist_ok=True)
    count = 0
    for name, body in GLYPHS.items():
        (SHELL_ICONS / f"{name}.svg").write_text(_wrap(body, DARK_FG), encoding="utf-8", newline="\n")
        (SHELL_ICONS / f"{name}-dark.svg").write_text(_wrap(body, LIGHT_FG), encoding="utf-8", newline="\n")
        count += 2

    for base, suffix, col_dark, col_light in ACCENT_VARIANTS:
        body = GLYPHS[base]
        (SHELL_ICONS / f"{base}-{suffix}.svg").write_text(_wrap(body, col_dark), encoding="utf-8", newline="\n")
        (SHELL_ICONS / f"{base}-{suffix}-dark.svg").write_text(_wrap(body, col_light), encoding="utf-8", newline="\n")
        count += 2

    APP_ICONS.mkdir(parents=True, exist_ok=True)
    (APP_ICONS / "nuka-wallpaper.svg").write_text(
        """<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="0 0 256 256">
  <rect x="16" y="16" width="224" height="224" rx="48" fill="#121218" stroke="#2D2D3A" stroke-width="4"/>
  <rect x="48" y="60" width="160" height="122" rx="18" fill="#1A1A23" stroke="#E8E8EE" stroke-width="8"/>
  <circle cx="92" cy="100" r="14" fill="#D4AF37"/>
  <path d="M56 168 L108 118 L142 150 L166 128 L200 168" fill="none" stroke="#E8E8EE" stroke-width="9" stroke-linecap="round" stroke-linejoin="round"/>
  <line x1="92" y1="204" x2="164" y2="204" stroke="#D4AF37" stroke-width="7" stroke-linecap="round"/>
</svg>
""",
        encoding="utf-8",
        newline="\n",
    )
    print(f"[OK] Generated {count} unified 16x16-grid architectural shell SVG icons")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
