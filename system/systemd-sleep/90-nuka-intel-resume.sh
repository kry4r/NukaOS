#!/usr/bin/env bash
# NukaOS Intel Lunar Lake / Panther Lake S0ix (s2idle) Post-Resume Hook
# Gently nudges HWP Energy Performance Preference (EPP) via power-profiles-daemon after deep PC10
# resume to mitigate post-s2idle 400 MHz LFM stickiness without crippling C-state battery life.
set -euo pipefail

STAGE="${1:-}"
[[ "${STAGE}" == "post" ]] || exit 0

# Only run on bare-metal Intel CPUs
grep -q 'GenuineIntel' /proc/cpuinfo 2>/dev/null || exit 0
if command -v systemd-detect-virt >/dev/null 2>&1 && systemd-detect-virt --vm --quiet; then
  exit 0
fi

# Re-apply active power profile to re-sync EPP / Panther Lake SoC power slider after S0ix exit
if command -v powerprofilesctl >/dev/null 2>&1; then
  CUR_PROFILE="$(powerprofilesctl get 2>/dev/null || true)"
  if [[ -n "${CUR_PROFILE}" ]]; then
    powerprofilesctl set "${CUR_PROFILE}" >/dev/null 2>&1 || true
  fi
fi
