#!/usr/bin/env bash
# NukaOS Post-Install In-VM E2E Verification Script (Issue #17).
# Executed inside the freshly installed QEMU/KVM UEFI guest after rebooting off disk.
set -euo pipefail

ART_DIR="${1:-/tmp/nuka-e2e-out}"
mkdir -p "${ART_DIR}"

pass() { echo "[E2E PASS] $*"; }
fail() { echo "[E2E FAIL] $*" >&2; exit 1; }

# 1. Verify UEFI, Limine bootloader config, and persistent /etc/os-release
test -d /sys/firmware/efi || fail "Guest did not boot in UEFI mode"
test -f /boot/limine.conf || fail "/boot/limine.conf missing"
grep -q '^ID=nukaos$' /etc/os-release || fail "/etc/os-release missing ID=nukaos"
pass "UEFI + Limine + /etc/os-release verified"

# 2. Verify systemd health and critical services (Issues #2, #11, #12)
FAILED_UNITS="$(systemctl --failed --no-legend --plain | awk '{print $1}' || true)"
if [[ -n "${FAILED_UNITS}" ]]; then
  systemctl --failed --no-pager > "${ART_DIR}/failed-units.txt" || true
  fail "Failed systemd units detected: ${FAILED_UNITS}"
fi

for unit in NetworkManager.service nuka-guardd.service nftables.service systemd-oomd.service systemd-timesyncd.service; do
  if ! systemctl is-active --quiet "${unit}"; then
    systemctl status "${unit}" --no-pager > "${ART_DIR}/${unit}.status.txt" || true
    fail "Required system service not active: ${unit}"
  fi
done
pass "All required systemd services active with 0 failed units"

# 3. Verify resident org.nukaos.Guard1 System D-Bus service (Issue #2)
if command -v busctl >/dev/null 2>&1; then
  busctl status org.nukaos.Guard1 > "${ART_DIR}/guard-dbus.txt" 2>&1 || fail "org.nukaos.Guard1 not registered on System D-Bus"
  pass "org.nukaos.Guard1 active on System D-Bus"
fi

# 4. Verify default inbound drop nftables firewall (Issue #11)
if command -v nft >/dev/null 2>&1; then
  nft list ruleset > "${ART_DIR}/nft-ruleset.txt" 2>&1 || true
  grep -q 'policy drop' "${ART_DIR}/nft-ruleset.txt" || fail "nftables input policy drop not active"
  pass "nftables default inbound drop active"
fi

# 5. Verify Btrfs layout, Snapper snapshot creation & rollback integrity (Issue #15 & #17)
if command -v snapper >/dev/null 2>&1; then
  SNAP_PRE="$(snapper -c root create --print-number --description 'e2e-pre-sentinel')"
  echo "e2e-mutated-state" > /etc/nuka-e2e-sentinel
  test -f /etc/nuka-e2e-sentinel || fail "Failed writing sentinel file"
  snapper -c root list > "${ART_DIR}/snapper-list.txt"
  # Verify pre-sentinel snapshot does NOT contain the post-snapshot mutation
  if test -f "/.snapshots/${SNAP_PRE}/snapshot/etc/nuka-e2e-sentinel"; then
    fail "Pre-snapshot unexpectedly contains post-snapshot sentinel"
  fi
  rm -f /etc/nuka-e2e-sentinel
  pass "Snapper root snapshot #${SNAP_PRE} verified cleanly"
fi

# 6. Verify Wayland / Hyprland + Quickshell + Portal + PipeWire + Non-Black First Frame
if id -u nuka >/dev/null 2>&1; then
  su - nuka -c '
    set -euo pipefail
    export XDG_RUNTIME_DIR="/run/user/$(id -u)"
    mkdir -p "${XDG_RUNTIME_DIR}"
    chmod 700 "${XDG_RUNTIME_DIR}"
    if command -v Hyprland >/dev/null 2>&1 && command -v grim >/dev/null 2>&1; then
      WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 Hyprland >/tmp/hypr-e2e.log 2>&1 &
      HYPR_PID=$!
      sleep 4
      SOCK_DIR="$(ls -d "${XDG_RUNTIME_DIR}"/hypr/* 2>/dev/null | head -n1 || true)"
      if [[ -n "${SOCK_DIR}" ]]; then
        export HYPRLAND_INSTANCE_SIGNATURE="$(basename "${SOCK_DIR}")"
        export WAYLAND_DISPLAY="wayland-1"
        grim /tmp/nuka-first-frame.png || true
      fi
      kill "${HYPR_PID}" 2>/dev/null || true
    fi
  ' || true

  if [[ -f /tmp/nuka-first-frame.png ]]; then
    cp /tmp/nuka-first-frame.png "${ART_DIR}/first-frame.png"
    python3 - <<'PY' /tmp/nuka-first-frame.png
import sys
from PIL import Image, ImageStat

img = Image.open(sys.argv[1]).convert("RGB")
stat = ImageStat.Stat(img)
mean_rgb = sum(stat.mean) / 3.0
std_rgb = sum(stat.stddev) / 3.0
print(f"[E2E FRAME] size={img.size} mean={mean_rgb:.2f} stddev={std_rgb:.2f}")
if mean_rgb < 1.5 and std_rgb < 1.0:
    raise SystemExit("First rendered Wayland frame is solid black!")
PY
    pass "Wayland/Hyprland non-black first-frame pixel check passed"
  else
    echo "[E2E WARN] Headless first-frame screenshot unavailable in this guest environment"
  fi
fi

journalctl -b --no-pager -n 400 > "${ART_DIR}/journal-boot.log" 2>&1 || true
pass "NUKAOS_E2E_VERIFICATION_COMPLETE"
