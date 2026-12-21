<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/nuka-logo-dark.png">
    <img src="docs/media/nuka-logo-light.png" width="112" height="112" alt="NukaOS logo">
  </picture>
</p>

<h1 align="center">NukaOS</h1>

<p align="center">
  <strong>Architectural Obsidian ↔ Alabaster Arch Linux workstation for developers and AI agents.</strong><br>
  Limine + Btrfs 3-second snapshot rollback, native Qt6/QML & Rust apps, system-wide Mihomo TUN routing, Plugin ecosystem, and a Polkit-guarded MCP control plane.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/base-Arch%20Linux-18181D?style=flat&logo=archlinux&logoColor=D4AF37" alt="Base Arch Linux">
  <img src="https://img.shields.io/badge/desktop-Hyprland%20%2B%20Quickshell%20%2B%20Qt6-2E2E36?style=flat" alt="Hyprland, Quickshell and Qt6">
  <img src="https://img.shields.io/badge/theme-Obsidian%20%E2%86%94%20Alabaster%20%2B%20Gold-D4AF37?style=flat" alt="Obsidian Alabaster Gold">
  <img src="https://img.shields.io/badge/license-MIT-18181D?style=flat" alt="MIT License">
</p>

<p align="center">
  <a href="#install--iso-releases">Install & ISO Releases</a> ·
  <a href="#why-nukaos">Why NukaOS</a> ·
  <a href="#architecture">Architecture</a> ·
  <a href="#subsystems">Subsystems</a> ·
  <a href="#developer-quick-start">Developer Quick Start</a> ·
  <a href="AGENTS.md">AGENTS.md</a>
</p>

## Why NukaOS

- **Unbreakable boot, dual-boot & snapshot loop.** Limine + Btrfs (`@`/`@home`/`@snapshots`/`@pkg`/`@log`) + Snapper (`SPACE_LIMIT`, `@home` periodic checkpoints, Restic/Borg encrypted backup) + `sd-btrfs-overlayfs` let you boot into any read-only snapshot in 3 seconds, preserve existing EFI/data disks (`ext4`/`btrfs`/`LVM`/`NTFS`/`exFAT`), and roll back cleanly.
- **Single-source Obsidian ↔ Alabaster visual & accessibility system.** One `theme/tokens.toml` + `~/.config/nuka/accessibility.toml` compiles and live-reloads 15+ surfaces (Hyprland, Quickshell, GPUI, Walker, Rofi, Ghostty, Starship, GTK3/4, Qt6/Kvantum, Fcitx5, SDDM, Limine, Bipolar Cursors) with WCAG 2.1 AA/AAA contrast, Reduce Motion, and global font scaling.
- **Composable hardware detection (including `nomodeset` PCI fallback).** Universal firmware base + live orthogonal probing across CPU vendor, `sysfs` DRM drivers (`xe`, `i915`, `amdgpu`, `nvidia`, `virtio_gpu`) with PCI Display Class fallback (`0x0300xx`/`0x0302xx`/`0x0380xx`) for Live ISO `nomodeset` and RTX 50 Blackwell (`nvidia-open-dkms`), battery form factor (avoiding mobile `thermald` or Intel iGPU codecs on KF desktops), and `hardware/quirks.toml`.
- **Native desktop ecosystem & First-Party Plugins.** `nuka-settings-gui` (20 modules incl. Network/VPN, Bluetooth, Users/Fingerprint, Storage, Printers, Privacy/Firewall, Accessibility), `nuka-files-gui` (with `--picker-mode` + D-Bus `xdg-desktop-portal-nuka`), `nuka-store-gui` (Flatpak + Tiered Updates + `fwupd` Firmware), 7-step `nuka-oobe-gui`, `nuka-capture` (native Rust screenshot/screen recorder), Dynamic Media Island, Dock, Kanban, Server Probe, and Performance HUD.
- **Hardened security & AI-Native control plane.** Default inbound-drop `nftables` firewall, GPG-signed `[nuka]` Pacman repo (`SigLevel = Required DatabaseOptional`), `systemd --user` / UWSM supervised session daemons, `nuka-mcp` (18 structured tools), and resident System D-Bus `nuka-guardd` (`org.nukaos.Guard1` + Polkit + global lock + pre-flight Snapper snapshot + JSONL audit).

## Install & ISO Releases

1. **Download ISO & Verify Checksum** from [GitHub Releases](https://github.com/kry4r/NukaOS/releases) (tagged stable releases and weekly `rolling` ISO builds both publish `SHA256SUMS`):
   ```bash
   sha256sum -c SHA256SUMS
   ```
2. **Flash to USB** via Ventoy (copy ISO directly) or `dd`:
   ```bash
   sudo dd bs=4M if=nukaos-*-x86_64.iso of=/dev/sdX status=progress oflag=sync
   ```
3. **NVIDIA RTX 50 (Blackwell) / Nouveau `nomodeset` Live Boot Note:**
   If the Live ISO hits black-screen issues on RTX 50 series GPUs before `nvidia-open-dkms` is installed, select the **`nomodeset` Safe Graphics** Limine boot entry. NukaOS's installer uses a **PCI Display Class sysfs fallback** so your RTX 50 GPU is still detected accurately and automatically provisioned with `nvidia-open-dkms` + `nvidia-utils` + `egl-wayland` on the installed system.
4. **Optional Workstation Packs** (selectable in Installer Step 02, OOBE Step 6, or post-install via `nuka-workstation-packs`):
   - **Container & Compatibility Pack**: `base-devel`, `cmake`, `ninja`, `docker`, `docker-compose`, `distrobox`
   - **NVIDIA CUDA & AI Compute Pack**: `cuda`, `cudnn`, `nvidia-container-toolkit` + CDI (`/etc/cdi/nvidia.yaml`)
   - **Wayland Remote Desktop**: Sunshine, RustDesk, UU Remote + `uuyc-hyprland-bridge`, and Virtual Headless Display (`nuka-display-profiles headless on`) — see [docs/REMOTE-DESKTOP.md](docs/REMOTE-DESKTOP.md).

## Architecture

| Layer | Core modules | Responsibility |
| :--- | :--- | :--- |
| **L0 Delivery & Install** | `iso/`, `packages/`, `nuka-installer`, `nuka-install-core`, `installer-gui/` | `archiso` Live ISO, GPG-signed `[nuka]` Pacman repo, Qt6 Wayland & TUI 10-stage Btrfs/LUKS2/Dual-Boot installer |
| **L1 Boot & Security** | `branding/`, Limine, Plymouth, SDDM, Snapper, `nftables`, `nuka-secureboot` | UEFI ESP, `systemd` initramfs + `sd-btrfs-overlayfs`, Secure Boot + multi-LUKS TPM2, default inbound-drop firewall |
| **L2–4 Desktop Shell** | Hyprland, `nuka-shell` (Quickshell), `system/systemd-user/`, `plugins/` | `systemd --user` / UWSM managed daemons, Top Bar, Dynamic Media Island, Dock, Kanban, Server Probe, Perf HUD, Wallpaper Studio |
| **L5–7 Native Apps** | `nuka-settings-gui`, `nuka-files-gui`, `nuka-store-gui`, `nuka-oobe-gui`, `nuka-portal`, `nuka-proxy`, `nuka-capture` | 20-module Settings, File Manager + Native FileChooser Portal, Software/Firmware Store, 7-step OOBE, Mihomo TUN router, Rust capture |
| **L8 AI Control Plane** | `nuka-mcp`, `nuka-guardd`, `nuka-heald`, `nuka-schedd`, `/etc/nuka/AGENTS.md` | 18-tool `rmcp` MCP server, resident System D-Bus `org.nukaos.Guard1` (Polkit + Snapper + audit), rolling-update guardrails |

## Subsystems

| Subsystem | Scope | Status |
| :--- | :--- | :--- |
| `nuka-core` | Paths, UDS codec, orthogonal hardware resolver + PCI Display Class fallback + workstation packs | **Implemented (v0.2.0)** |
| `nuka-theme` | Single-source `tokens.toml` + `accessibility.toml` compiler (WCAG AA/AAA, Reduce Motion, Font Scale) | **Implemented (v0.2.0)** |
| `nuka-install-core` & `installer-gui` | 10-stage Btrfs/LUKS2/Limine installer, dual-boot ESP reuse, extra data disks (`LVM`/`NTFS`/`exFAT`), non-destructive `/home` | **Implemented (v0.2.0)** |
| `nuka-guardd` & `nuka-mcp` | Resident System D-Bus daemon (`org.nukaos.Guard1`, Polkit, pre-snapshot, JSONL audit) + 18-tool MCP server | **Implemented (v0.2.0)** |
| `nuka-portal` & `nuka-files-gui` | D-Bus `xdg-desktop-portal-nuka` + native `--picker-mode`, full MIME matrix, GVFS SMB/MTP | **Implemented (v0.2.0)** |
| `nuka-proxy` | Hardened Mihomo TUN compiler, Clash YAML import, persistent Remote Desktop P2P & intranet `DIRECT` presets | **Implemented (v0.2.0)** |
| `nuka-shell`, `nuka-plugins` & `nuka-capture` | `systemd --user` session units, Media Island, Dock, Kanban, Server Probe (`serverstatus` + CF Tunnel), Perf HUD, Rust capture | **Implemented (v0.2.0)** |
| `nuka-settings-gui`, `nuka-store-gui`, `nuka-oobe-gui` | 20-tab Settings (Network/BT/Users/Storage/Printers/Firewall/A11y), Software & Firmware Store, 7-step OOBE + Hyprland tour | **Implemented (v0.2.0)** |
| `tools/nuka-update`, `nuka-backup`, `nuka-secureboot` | GPG-enforced OTA, Btrfs/Arch News/DKMS/`.pacnew` gates, `@home` Snapper + Restic/Borg backup, multi-LUKS TPM2 | **Implemented (v0.2.0)** |
| `tests/e2e-qemu` & CI/CD | QEMU/KVM + OVMF UEFI E2E suite, rolling ISO CI with `SHA256SUMS`, GPG-signed `[nuka]` repo CI | **Implemented (v0.2.0)** |

## Developer Quick Start

Requires Rust 1.86+ and Python 3.10+ with `Pillow`. ISO and Pacman package builds run inside Arch Linux containers via GitHub Actions.

```bash
# Format, lint, and run all workspace unit tests
cargo fmt --all -- --check
cargo clippy --workspace --all-targets
cargo test --workspace

# Validate WCAG 2.1 AA contrast across Obsidian (dark) & Alabaster (light) palettes
cargo run -p nuka-theme -- validate --tokens theme/tokens.toml

# Run QEMU/KVM UEFI E2E install-and-boot test locally on Linux
./tests/e2e-qemu/run-e2e.sh --iso out/nukaos-*-x86_64.iso --matrix standard
```

### CI & `[skip ci]` Commit Policy

- Code, packaging (`packages/*/PKGBUILD`), `iso/`, `system/`, `tools/`, `apps/`, `shell/`, `plugins/`, and workflow changes **must never** use `[skip ci]` so `ci-rust.yml` and `build-repo.yml` keep the GPG-signed `[nuka]` repository in sync with `main`.
- `[skip ci]` is permitted **only** for pure documentation or static design mockups (`docs/**`, `*.md` only).

## Documentation

[Architecture v1](docs/ARCHITECTURE.md) · [Architecture v2](docs/ARCHITECTURE-V2.md) · [Architecture v3](docs/ARCHITECTURE-V3.md) · [Remote Desktop Guide](docs/REMOTE-DESKTOP.md) · [QEMU E2E Suite](tests/e2e-qemu/README.md) · [AI Collaboration Contract (`AGENTS.md`)](AGENTS.md)

## License

NukaOS is licensed under the [MIT License](Cargo.toml).
