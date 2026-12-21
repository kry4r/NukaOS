# NukaOS QEMU/KVM + OVMF UEFI E2E Test Suite

Automated end-to-end verification pipeline covering Live ISO boot → unattended 10-stage install → reboot into Limine/Btrfs → systemd/D-Bus/nftables/Snapper/Wayland non-black first-frame checks (Issue #17).

## Test Matrix

| Scenario | Plan | Coverage |
| :--- | :--- | :--- |
| `standard` | [plans/standard.json](plans/standard.json) | GPT + 2 GiB ESP + Btrfs (`@`/`@home`/`@snapshots`/`@pkg`/`@log`) + Limine + Snapper |
| `luks2` | [plans/luks2.json](plans/luks2.json) | LUKS2 `aes-xts-plain64` + `argon2id` encrypted root + passphrase unlock |
| `reuse-efi` | [plans/reuse-efi.json](plans/reuse-efi.json) | Dual-boot `ReuseEfiAndFreeSpace` + tight ESP single-kernel trim + extra `ext4` data disk (`nofail`) |

## Local Execution (Linux with QEMU/KVM + OVMF)

```bash
# Install prerequisites (Arch Linux)
sudo pacman -S --needed qemu-desktop edk2-ovmf dosfstools mtools python-pillow

# Run standard scenario against a built ISO
./tests/e2e-qemu/run-e2e.sh --iso out/nukaos-0.2.0-x86_64.iso --matrix standard

# Run full matrix (standard + luks2 + reuse-efi)
./tests/e2e-qemu/run-e2e.sh --iso out/nukaos-0.2.0-x86_64.iso --matrix all --artifacts out/e2e
```

## CI Integration

`.github/workflows/build-iso.yml` executes the `e2e-qemu-gate` job after `build-iso` and gates official Release publication on E2E verification, uploading serial logs, `journalctl`, and rendered frame captures as workflow artifacts.
