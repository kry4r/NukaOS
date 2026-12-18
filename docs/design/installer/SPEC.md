# NukaOS Graphical Installer — Design-to-Code Specification

> **Design Rule**: Every graphical screen in NukaOS (`installer-gui`, `sddm`, `nuka-oobe`, `nuka-settings`, `nuka-files`, `quickshell`) is designed visually first and then implemented pixel-faithfully against its approved mockups.

## 1. Approved Visual Mockups (`16:9` Reference Set)

| File | Step / Asset | Role in Implementation |
| --- | --- | --- |
| `00-wallpaper-obsidian-gold.jpg` | Bespoke Live Wallpaper | Bundled directly into `nuka-installer` & Live ISO as full-bleed backdrop behind the floating installer window |
| `01-welcome-preflight.jpg` | Step 01 · Welcome & Preflight | Floating window chrome, Live top shell bar, Libadwaita boxed-list readiness rows, Simulation toggle |
| `02-hardware-drivers.jpg` | Step 02 · Hardware & Drivers | 3-column hardware summary cards, monochrome synthesized package pills, optional quirks toggle list |
| `03-storage-encryption.jpg` | Step 03 · Storage & Encryption | Gold-ringed selected NVMe card, monochrome + gold Btrfs 5-subvolume segmented bar, LUKS2/Limine/ZRAM switches |
| `04-identity-regional.jpg` | Step 04 · Identity & Regional | Grouped 2-column form inputs (Hostname/Username/Passwords with visibility & match icons) + 3 dropdown rows |
| `05-review-confirm.jpg` | Step 05 · Review & Confirm | Key-value summary boxed-list, restrained amber erase banner with inline JSON inspection pill, `Install NukaOS` CTA |
| `06-install-progress.jpg` | Step 06 · Installing NukaOS | Centered gold-ringed logo medallion, metallic gold linear progress bar, rotating feature highlight card, collapsible log pill |

## 2. Extracted Measurements & Tokens (1:1 QML Mapping)

### Shell Frame & Window Geometry
- **Desktop Backdrop**: `00-wallpaper-obsidian-gold.jpg` (`Image.PreserveAspectCrop`, smooth).
- **Live Top Bar**: `32px` height, `#0B0B0E` at `82%` opacity, `1px` bottom hairline `rgba(255,255,255,0.06)`.
  - Left: `"NukaOS Live"` compact rounded pill (`#1C1C23`, `radius: 10`, `12px` Inter Medium `#F2F2F4`).
  - Center: live system clock (`ddd HH:mm`, `12px` Inter Medium `#F2F2F4`).
  - Right: crisp minimal SVG line icons (Wi-Fi / Battery / Power, `16px`, `#DCDCE4`), clicking Wi-Fi opens the inline Wi-Fi popover, clicking Power offers Reboot / Poweroff.
- **Floating Installer Window**:
  - Centered in viewport beneath the 32px top bar, scaled gracefully (`min(width - 96, 1080)` × `min(height - 96, 690)` on 1280×800+, maximizing gracefully on small screens).
  - Outer radius `20px`, `clip: true`, outer `1px` alabaster hairline `rgba(255,255,255,0.11)`, layered soft ambient shadow rectangles around window.

### Two-Pane Split Proportions
- **Left Sidebar**: `224px` fixed width, `#111115`, right `1px` divider `rgba(255,255,255,0.07)`.
  - Brand Header: `28×28` `nuka-logo.svg` + `"NukaOS"` (`15px` DemiBold `#F5F5F7`) + `"Installer"` (`11px` `#8C8C98`), separated below by `1px` hairline `rgba(255,255,255,0.07)`.
  - 6-Step List: `38px` row height, `10px` radius; NO outer borders on step rows!
    - Done: `16px` circle `#48A868` with crisp white check SVG, `#B8B8C4` text.
    - Active: row fill `#202028`, `12px` filled brushed gold circle `#D4AF37`, `#F5F5F7` DemiBold text.
    - Pending: `12px` hollow circle (`1.5px` border `#525260`), `#7D7D8C` text.
  - Bottom Status Strip: `1px` top hairline, `8px` status dot (`#48A868` online / `#D4AF37` dry-run / `#D96B6B` offline) + quiet `"Online · Wired"` / `"Offline"` caption.
- **Right Main Stage**: `#17171D` fill, `40px` horizontal / `32px` top padding.
  - Top-right quiet circular close/terminal button (`28×28`, `#23232C`, `×` SVG).
  - Page Header: `26px` DemiBold `#F5F5F7` title + `13px` `#9A9AA8` subtitle (`22px` gap below).
  - **Libadwaita Boxed-List Group (`NukaBoxedGroup.qml`)**: `#202028` fill, `14px` radius, `1px` border `rgba(255,255,255,0.08)`, internal `1px` row dividers `rgba(255,255,255,0.06)`.
  - **Row Icon Badge**: `36×36` circle `#282832` with `18px` crisp monochrome SVG line icon (`#DCDCE4`).
  - **Switches (`NukaSwitch.qml`)**: `44×24` pill; OFF `#363642` track + `#C8C8D2` thumb; ON brushed gold `#D4AF37` track + `#FFFFFF` thumb.
  - **Primary CTA (`GoldButton.qml`)**: `38px` height, `10px` radius (or `19px` pill), brushed gradient `#C8A02C` → `#E5C55E`, `#0B0B0E` SemiBold `13px` text, zero neon glow.
  - **Secondary Ghost Pill (`GhostButton.qml`)**: `38px` height, `10px` radius, `#25252E` fill, `1px` `rgba(255,255,255,0.09)` border, `#E2E2EA` Medium `13px` text.
  - **Persistent Footer Bar**: `68px` height, `1px` top hairline `rgba(255,255,255,0.07)`, `40px` horizontal padding.

### Custom Monochrome SVG Icon Set (Bundled in `installer-gui/icons/`)
All UI icons will be crisp local 1.75px-stroke monochrome SVGs (matching the mockups cleanly with zero emoji/Unicode glyph fallbacks):
- `cpu.svg`, `gpu.svg`, `laptop.svg`, `wifi.svg`, `drive.svg`, `shield.svg`, `flask.svg`, `lock.svg`, `layers.svg`, `memory.svg`, `user.svg`, `globe.svg`, `translate.svg`, `server.svg`, `warning.svg`, `power.svg`, `volume.svg`, `check.svg`, `chevron-down.svg`, `eye.svg`, `close.svg`.
