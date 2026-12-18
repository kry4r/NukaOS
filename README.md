<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/nuka-logo-dark.png">
    <img src="docs/media/nuka-logo-light.png" width="112" height="112" alt="NukaOS logo">
  </picture>
</p>

<h1 align="center">NukaOS</h1>

<p align="center">
  <strong>Obsidian-Alabaster-Gold Arch Linux workstation for developers and AI agents.</strong><br>
  Limine + Btrfs 3-second snapshot rollback, Rust/GPUI native apps, system-wide Mihomo TUN routing, and a guarded MCP control plane.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/base-Arch%20Linux-18181D?style=flat&logo=archlinux&logoColor=D4AF37" alt="Base Arch Linux">
  <img src="https://img.shields.io/badge/desktop-Hyprland%20%2B%20GPUI-2E2E36?style=flat" alt="Hyprland and GPUI">
  <img src="https://img.shields.io/badge/theme-Obsidian%20%E2%86%94%20Alabaster%20%2B%20Gold-D4AF37?style=flat" alt="Obsidian Alabaster Gold">
  <img src="https://img.shields.io/badge/license-MIT-18181D?style=flat" alt="MIT License">
</p>

<p align="center">
  <a href="#quick-start">Quick start</a> ·
  <a href="#why-nukaos">Why NukaOS</a> ·
  <a href="#architecture">Architecture</a> ·
  <a href="#subsystems">Subsystems</a> ·
  <a href="docs/ARCHITECTURE.md">Full engineering spec</a> ·
  <a href="AGENTS.md">AGENTS.md</a>
</p>

## Why NukaOS

- **Unbreakable boot & snapshot loop.** Limine + Btrfs (`@`/`@home`/`@snapshots`/`@pkg`/`@log`) + Snapper + `sd-btrfs-overlayfs` let you boot into any read-only snapshot in 3 seconds and restore cleanly without touching `/home` or `/var/log`.
- **Single-source Obsidian–Alabaster–Gold visual system.** One `theme/tokens.toml` compiles and live-reloads 10+ surfaces (Hyprland, Quickshell, GPUI, Walker, Ghostty, Starship, GTK3/4, Qt6/Kvantum, Fcitx5, SDDM, Limine) with automatic WCAG 2.1 AA contrast validation and SHA-256 idempotent writes.
- **Rust + GPUI native ecosystem.** Shared `nuka-ui` primitives power both `nuka-files` (async Arke-style file manager backed by permission-isolated `fanotify` global indexing) and `nuka-settings` (first-class system settings with integrated Mihomo TUN visual routing).
- **Composable hardware detection.** One universal firmware base (`linux`/`linux-lts` + `linux-firmware` + `sof-firmware` + `mesa`) dynamically composed from live CPU vendor, `sysfs` bound DRM drivers (`xe`, `i915`, `amdgpu`, `nvidia`, `virtio_gpu`), battery form factor, and optional `hardware/quirks.toml` — zero per-CPU static profile sprawl across Intel Lunar/Panther Lake, AMD Ryzen 7 H 255, hybrid NVIDIA laptops, and VMs.
- **AI-Native with hard safety rails.** `nuka-mcp` (official Rust `rmcp` SDK) exposes structured system tools to Claude Code, Codex, Gemini CLI, and OpenCode, while every privileged system write is serialized through `nuka-guardd` (D-Bus + Polkit + global lock + automatic pre-flight Snapper snapshot + JSONL audit log).

## Architecture

| Layer | Core modules | Responsibility |
| :--- | :--- | :--- |
| **L0 Delivery & Install** | `iso/`, `packages/`, `nuka-installer`, `nuka-install-core` | `archiso` Live ISO, GPG-signed `[nuka]` Pacman repo, `ratatui` keyboard TUI + 10-stage deterministic installer |
| **L1 Boot & Identity** | `branding/`, Limine, Plymouth, SDDM, Snapper | 2 GiB ESP, `systemd` initramfs + `sd-btrfs-overlayfs`, flicker-free KMS boot, persistent `os-release` ALPM hook |
| **L2–4 Desktop Shell** | Hyprland, `nuka-shell` (Quickshell QML), Walker + Elephant, Ghostty, Zsh, Fcitx5/Rime | Minimal monochrome-gold Wayland shell, `<25ms` launcher, `<50ms` Zsh cold start, native `text-input-v3` IME |
| **L5–7 Native Rust Apps** | `nuka-core`, `nuka-theme`, `nuka-ui`, `nuka-files`, `nuka-indexd`, `nuka-fswatchd`, `nuka-settings`, `nuka-proxy` | Shared GPUI component library, single-source theme compiler, `<10ms` full-disk file search, system settings & Mihomo TUN routing |
| **L8 AI Control Plane** | `nuka-mcp`, `nuka-guardd`, `nuka-oobe`, `/etc/nuka/AGENTS.md` | Structured MCP tools (`dry_run` + validation), Polkit-guarded privileged transactions, pre-change Snapper snapshots & audit log |

## Subsystems

| Subsystem | Scope | Status |
| :--- | :--- | :--- |
| `nuka-core` | Paths, UDS framing codec, structured errors, dynamic hardware capability resolver, JSON Schema export | **Implemented (Phase 0)** |
| `nuka-theme` | `theme/tokens.toml` compiler, WCAG 2.1 AA auditor, 10+ target templates, SHA-256 atomic apply | **Implemented (Phase 0)** |
| Brand asset pipeline | Master `nuka-logo.svg` + automated icon, Fastfetch, Limine wallpaper, and 48-frame Plymouth generator | **Implemented (Phase 0)** |
| Packaging & CI | `nuka-keyring`, `nuka-branding`, `nuka-cli-suite` PKGBUILDs, `archiso` profile, GitHub Actions (`ci-rust` / `build-repo` / `build-iso`) | **Implemented (Phase 0)** |
| `nuka-install-core` & `nuka-installer-gui` | Fullscreen Obsidian-Gold Wayland graphical installer (`cage` + Qt6/QML) driving deterministic 10-stage Rust Btrfs/LUKS2/Limine engine | **Implemented (Phase 1)** |
| `nuka-boot-themes` | Limine 1080p wallpaper & generator, 48-frame Plymouth animation, Qt6 QML SDDM theme, dual-mode `nuka-fetch` | **Implemented (Phase 1)** |
| Desktop shell & `nuka-proxy` | Modular Hyprland, stripped Caelestia Quickshell, Walker/Elephant, Ghostty/Fcitx5, hardened `nuka-mihomo.service` | Planned (Phase 2) |
| `nuka-ui`, `nuka-settings`, `nuka-files`, `nuka-indexd` | GPUI Wayland smoke gate, native settings + visual proxy router, Arke-style file manager + `fanotify` index | Planned (Phase 3) |
| `nuka-guardd` & `nuka-mcp` | System D-Bus privileged transaction guard, 18-tool `rmcp` MCP server, real-hardware v0.1.0 ISO release | Planned (Phase 4) |

## Quick Start

Requires Rust 1.86+ (for workspace validation on Windows / macOS / Linux) and Python 3.10+ with `Pillow` (for brand asset verification). ISO and Pacman package builds run inside Arch Linux containers via GitHub Actions.

```bash
# Format, lint, and run all workspace unit tests
cargo fmt --all -- --check
cargo clippy --workspace --all-targets
cargo test --workspace

# Validate WCAG 2.1 AA contrast across Obsidian (dark) & Alabaster (light) palettes
cargo run -p nuka-theme -- validate --tokens theme/tokens.toml

# Dry-compile all 10+ theme targets into a local preview directory
cargo run -p nuka-theme -- apply \
  --tokens theme/tokens.toml \
  --templates theme/templates \
  --output-root target/theme-preview \
  --no-reload

# Verify brand vector-to-media derivation pipeline
python assets/logo/derive-assets.py --check
```

## Documentation

[Architecture & 26-step Runbook](docs/ARCHITECTURE.md) · [Windows VMware Dev Guide](docs/VMWARE_DEV.md) · [AI Collaboration Contract (`AGENTS.md`)](AGENTS.md) · [Design Tokens](theme/tokens.toml) · [Optional Hardware Quirks](hardware/quirks.toml)

## License

NukaOS is licensed under the [MIT License](Cargo.toml).
