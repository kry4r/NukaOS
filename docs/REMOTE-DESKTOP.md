# NukaOS Wayland Remote Desktop & Mihomo P2P Direct Guide

NukaOS runs Hyprland on Wayland with a hardened inbound firewall (`nftables`) and built-in Mihomo TUN routing. This guide covers zero-friction remote access for workstation and GPU compute hosts.

## 1. Mihomo P2P & Intranet Direct Bypass (Preserved Across Subscriptions)

Enable the persistent `remote_desktop_p2p` direct bypass preset so remote desktop processes (`uuyc`, `uuyc_server`, `sunshine`, `rustdesk`, `moonlight`, `parsec`) and corporate intranet suffixes always bypass TUN proxy hops — even after importing or refreshing Clash/Mihomo subscription YAMLs:

```bash
# Enable built-in remote desktop & P2P direct preset
nuka-proxy direct-presets --remote-desktop-p2p true

# Add company intranet domain suffix or custom process
nuka-proxy direct-presets --add-intranet corp.company.local --add-process my-vpn

# Recompile and hot-reload Mihomo
nuka-proxy apply
```

This is also directly toggleable in **Nuka Settings → Proxy → Rules → Direct Bypass Presets**.

## 2. Headless Virtual Display (No Physical Monitor Attached)

When controlling a headless GPU compute workstation without a monitor plugged in:

```bash
# Create virtual 1920x1080@60 (or 2560x1440@60) display
nuka-remote-desktop headless on 2560x1440@60

# Remove virtual display when done
nuka-remote-desktop headless off
```

Also toggleable in **Nuka Settings → Displays → Virtual Headless Display**.

## 3. Recommended Remote Desktop Stacks

### Option A: Sunshine + Moonlight (Open Source, Lowest Latency, HDR/60–120fps)
```bash
sudo pacman -S sunshine
nuka-remote-desktop setup sunshine
```
Opens TCP `47984-47990` & UDP `47998-48010` in `/etc/nuka/firewall-ports.nft`, grants `cap_sys_admin` for KMS capture, enables `sunshine.service`, and pairs with Moonlight clients.

### Option B: RustDesk (Open Source, Native Wayland PipeWire Portal)
```bash
paru -S rustdesk-bin
nuka-remote-desktop setup rustdesk
```

### Option C: NetEase UU Remote (`uuyc`) + `uuyc-hyprland-bridge`
Because UU Remote's Linux client relies on GNOME Mutter D-Bus capture APIs, NukaOS provides first-class Hyprland plugin autoload & ABI upgrade warnings:

1. Install UU Remote + `uuyc-hyprland-bridge` (AUR `uu-remote-official-bin-hyprland` or build `libuuyc-hyprland-bridge.so` into `/usr/lib/hyprland/`).
2. Enable autoload in Hyprland:
   ```bash
   nuka-remote-desktop enable-uuyc-bridge
   ```
3. Whenever `hyprland` upgrades via `pacman -Syu` / `nuka-update`, `/usr/share/libalpm/hooks/92-nuka-hyprland-abi.hook` and `nuka-update check` automatically remind you to rebuild C++ ABI-bound plugins against the new Hyprland headers.
