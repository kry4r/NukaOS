#!/usr/bin/env bash
# NukaOS QEMU/KVM + OVMF UEFI End-to-End Test Runner (Issue #17).
# Boots a built Live ISO, executes an unattended 10-stage install (`standard`, `luks2`,
# or `reuse-efi`), reboots from the virtual disk, and runs `verify-installed.sh`.
#
# Usage:
#   ./tests/e2e-qemu/run-e2e.sh --iso out/nukaos-0.2.0-x86_64.iso --matrix standard
#   ./tests/e2e-qemu/run-e2e.sh --iso out/nukaos-0.2.0-x86_64.iso --matrix all --artifacts out/e2e
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ISO_PATH=""
MATRIX="standard"
ARTIFACTS_DIR="${SCRIPT_DIR}/artifacts"
RAM_MB="${NUKA_E2E_RAM_MB:-4096}"
CPUS="${NUKA_E2E_CPUS:-4}"
TIMEOUT_SEC="${NUKA_E2E_TIMEOUT_SEC:-900}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --iso) ISO_PATH="$2"; shift 2 ;;
    --matrix) MATRIX="$2"; shift 2 ;;
    --artifacts) ARTIFACTS_DIR="$2"; shift 2 ;;
    --ram) RAM_MB="$2"; shift 2 ;;
    --cpus) CPUS="$2"; shift 2 ;;
    --timeout) TIMEOUT_SEC="$2"; shift 2 ;;
    -h|--help)
      sed -n '2,12p' "$0"
      exit 0
      ;;
    *) echo "Unknown argument: $1" >&2; exit 2 ;;
  esac
done

if [[ -z "${ISO_PATH}" || ! -f "${ISO_PATH}" ]]; then
  echo "Error: --iso <path-to-nukaos.iso> is required and must exist." >&2
  exit 1
fi

for bin in qemu-system-x86_64 qemu-img python3; do
  command -v "${bin}" >/dev/null 2>&1 || {
    echo "Error: missing required tool '${bin}'" >&2
    exit 1
  }
done

# Locate OVMF UEFI firmware across Arch, Debian/Ubuntu, and Fedora hosts
OVMF_CODE=""
OVMF_VARS=""
for cand in \
  "/usr/share/edk2/x64/OVMF_CODE.4m.fd:/usr/share/edk2/x64/OVMF_VARS.4m.fd" \
  "/usr/share/OVMF/OVMF_CODE_4M.fd:/usr/share/OVMF/OVMF_VARS_4M.fd" \
  "/usr/share/OVMF/OVMF_CODE.fd:/usr/share/OVMF/OVMF_VARS.fd" \
  "/usr/share/qemu/OVMF.fd:/usr/share/qemu/OVMF.fd"; do
  c="${cand%%:*}"
  v="${cand##*:}"
  if [[ -f "${c}" && -f "${v}" ]]; then
    OVMF_CODE="${c}"
    OVMF_VARS="${v}"
    break
  fi
done
if [[ -z "${OVMF_CODE}" ]]; then
  echo "Error: OVMF UEFI firmware not found (install edk2-ovmf / ovmf)." >&2
  exit 1
fi

ACCEL_ARGS=("-accel" "tcg")
CPU_MODEL="qemu64"
if [[ -r /dev/kvm && -w /dev/kvm ]]; then
  ACCEL_ARGS=("-enable-kvm")
  CPU_MODEL="host"
fi

mkdir -p "${ARTIFACTS_DIR}"

run_scenario() {
  local scenario="$1"
  local plan_file="${SCRIPT_DIR}/plans/${scenario}.json"
  if [[ ! -f "${plan_file}" ]]; then
    echo "Error: unknown matrix scenario '${scenario}' (missing ${plan_file})" >&2
    return 1
  fi

  local work_dir="${ARTIFACTS_DIR}/${scenario}"
  rm -rf "${work_dir}"
  mkdir -p "${work_dir}"

  echo "=== [E2E:${scenario}] Preparing UEFI disk & seed image ==="
  local disk_img="${work_dir}/disk.qcow2"
  local vars_img="${work_dir}/OVMF_VARS.fd"
  cp -f "${OVMF_VARS}" "${vars_img}"
  qemu-img create -f qcow2 "${disk_img}" 48G >/dev/null

  local extra_drives=()
  if [[ "${scenario}" == "reuse-efi" ]]; then
    local data_img="${work_dir}/data.qcow2"
    qemu-img create -f qcow2 "${data_img}" 4G >/dev/null
    extra_drives+=("-drive" "file=${data_img},if=virtio,format=qcow2")
  fi

  # Package unattended plan + verify script onto a small FAT seed volume mounted by Live ISO
  local seed_img="${work_dir}/seed.img"
  truncate -s 16M "${seed_img}"
  if command -v mkfs.fat >/dev/null 2>&1 && command -v mcopy >/dev/null 2>&1; then
    mkfs.fat -F 16 -n NUKA_E2E "${seed_img}" >/dev/null
    mcopy -i "${seed_img}" "${plan_file}" ::/plan.json
    mcopy -i "${seed_img}" "${SCRIPT_DIR}/verify-installed.sh" ::/verify-installed.sh
  fi

  # Phase 1: Boot Live ISO -> wait for live shell -> run unattended installer
  local serial_install="${work_dir}/serial-install.log"
  local serial_boot="${work_dir}/serial-boot.log"

  echo "=== [E2E:${scenario}] Phase 1: Live ISO boot & unattended install ==="
  python3 - <<'PY' \
    "${OVMF_CODE}" "${vars_img}" "${ISO_PATH}" "${disk_img}" "${seed_img}" \
    "${serial_install}" "${RAM_MB}" "${CPUS}" "${CPU_MODEL}" "${TIMEOUT_SEC}" \
    "${ACCEL_ARGS[*]}" "${extra_drives[*]:-}"
import os, shlex, subprocess, sys, time

(
    ovmf_code, vars_img, iso_path, disk_img, seed_img,
    serial_log, ram_mb, cpus, cpu_model, timeout_s,
    accel_str, extra_str
) = sys.argv[1:13]
timeout_s = int(timeout_s)

cmd = [
    "qemu-system-x86_64",
    *shlex.split(accel_str),
    "-cpu", cpu_model,
    "-smp", cpus,
    "-m", ram_mb,
    "-machine", "q35",
    "-drive", f"if=pflash,format=raw,readonly=on,file={ovmf_code}",
    "-drive", f"if=pflash,format=raw,file={vars_img}",
    "-drive", f"file={disk_img},if=virtio,format=qcow2",
    "-drive", f"file={seed_img},if=virtio,format=raw,readonly=on",
    "-cdrom", iso_path,
    "-boot", "order=d",
    "-device", "virtio-vga",
    "-display", "none",
    "-serial", "stdio",
    "-monitor", "none",
    "-no-reboot",
]
if extra_str.strip():
    cmd.extend(shlex.split(extra_str))

print("Launching QEMU Phase 1:", " ".join(cmd), flush=True)
with open(serial_log, "wb") as logf:
    proc = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    buf = b""
    deadline = time.monotonic() + timeout_s
    installed = False
    prompt_sent = False
    while time.monotonic() < deadline:
        chunk = proc.stdout.read(256) if proc.stdout else b""
        if not chunk:
            if proc.poll() is not None:
                break
            time.sleep(0.2)
            continue
        logf.write(chunk)
        logf.flush()
        buf = (buf + chunk)[-8192:]
        if not prompt_sent and (b"nukaos login:" in buf or b"root@nukaos" in buf or b"~ #" in buf):
            prompt_sent = True
            script = (
                "mkdir -p /mnt/e2e-seed && mount LABEL=NUKA_E2E /mnt/e2e-seed\n"
                "nuka-installer --unattended-plan /mnt/e2e-seed/plan.json && echo NUKA_E2E_INSTALL_OK || echo NUKA_E2E_INSTALL_ERR\n"
                "poweroff -f\n"
            )
            proc.stdin.write(script.encode())
            proc.stdin.flush()
        if b"NUKA_E2E_INSTALL_OK" in buf:
            installed = True
        if b"NUKA_E2E_INSTALL_ERR" in buf:
            proc.terminate()
            raise SystemExit("Unattended installer failed; see " + serial_log)
    if proc.poll() is None:
        proc.terminate()
        proc.wait(timeout=10)
    if not installed:
        raise SystemExit(f"Timed out or exited before NUKA_E2E_INSTALL_OK (see {serial_log})")
PY

  echo "=== [E2E:${scenario}] Phase 2: Boot installed disk & run verify-installed.sh ==="
  python3 - <<'PY' \
    "${OVMF_CODE}" "${vars_img}" "${disk_img}" "${seed_img}" \
    "${serial_boot}" "${RAM_MB}" "${CPUS}" "${CPU_MODEL}" "${TIMEOUT_SEC}" \
    "${ACCEL_ARGS[*]}" "${extra_drives[*]:-}"
import shlex, subprocess, sys, time

(
    ovmf_code, vars_img, disk_img, seed_img,
    serial_log, ram_mb, cpus, cpu_model, timeout_s,
    accel_str, extra_str
) = sys.argv[1:12]
timeout_s = int(timeout_s)

cmd = [
    "qemu-system-x86_64",
    *shlex.split(accel_str),
    "-cpu", cpu_model,
    "-smp", cpus,
    "-m", ram_mb,
    "-machine", "q35",
    "-drive", f"if=pflash,format=raw,readonly=on,file={ovmf_code}",
    "-drive", f"if=pflash,format=raw,file={vars_img}",
    "-drive", f"file={disk_img},if=virtio,format=qcow2",
    "-drive", f"file={seed_img},if=virtio,format=raw,readonly=on",
    "-device", "virtio-vga",
    "-display", "none",
    "-serial", "stdio",
    "-monitor", "none",
    "-no-reboot",
]
if extra_str.strip():
    cmd.extend(shlex.split(extra_str))

print("Launching QEMU Phase 2:", " ".join(cmd), flush=True)
with open(serial_log, "wb") as logf:
    proc = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    buf = b""
    deadline = time.monotonic() + timeout_s
    verified = False
    logged_in = False
    while time.monotonic() < deadline:
        chunk = proc.stdout.read(256) if proc.stdout else b""
        if not chunk:
            if proc.poll() is not None:
                break
            time.sleep(0.2)
            continue
        logf.write(chunk)
        logf.flush()
        buf = (buf + chunk)[-8192:]
        if b"Please enter passphrase" in buf:
            proc.stdin.write(b"nuka-e2e-luks-passphrase\n")
            proc.stdin.flush()
            buf = b""
        if not logged_in and b"login:" in buf:
            logged_in = True
            proc.stdin.write(
                b"root\n"
                b"mkdir -p /mnt/e2e-seed && mount LABEL=NUKA_E2E /mnt/e2e-seed\n"
                b"bash /mnt/e2e-seed/verify-installed.sh /tmp/nuka-e2e-out || echo NUKA_E2E_VERIFY_ERR\n"
                b"poweroff -f\n"
            )
            proc.stdin.flush()
        if b"NUKAOS_E2E_VERIFICATION_COMPLETE" in buf:
            verified = True
        if b"NUKA_E2E_VERIFY_ERR" in buf:
            proc.terminate()
            raise SystemExit("Post-install verification failed; see " + serial_log)
    if proc.poll() is None:
        proc.terminate()
        proc.wait(timeout=10)
    if not verified:
        raise SystemExit(f"Timed out or exited before NUKAOS_E2E_VERIFICATION_COMPLETE (see {serial_log})")
PY

  echo "=== [E2E:${scenario}] PASSED ==="
}

if [[ "${MATRIX}" == "all" ]]; then
  for sc in standard luks2 reuse-efi; do
    run_scenario "${sc}"
  done
else
  run_scenario "${MATRIX}"
fi
