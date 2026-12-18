#!/usr/bin/env python3
"""NukaOS Obsidian-Alabaster-Gold Graphical Installer (Qt6 QML + PySide6).

Pixel-faithful implementation of the approved Fedora Workstation / Libadwaita
design sheets (`docs/design/installer/SPEC.md`), driving the tested Rust
`nuka-installer api` (`nuka-install-core`) backend over JSON / NDJSON IPC.
"""

from __future__ import annotations

from datetime import datetime
import json
import os
from pathlib import Path
import shutil
import stat
import subprocess
import sys
import tempfile

from PySide6.QtCore import Property, QObject, QProcess, QProcessEnvironment, QTimer, QUrl, Signal, Slot
from PySide6.QtGui import QFont, QFontDatabase, QGuiApplication
from PySide6.QtQml import QQmlApplicationEngine

SCRIPT_DIR = Path(__file__).resolve().parent


def _resolve_logo_url() -> str:
    candidates = [
        Path("/usr/share/pixmaps/nukaos.svg"),
        SCRIPT_DIR.parent / "assets" / "logo" / "nuka-logo.svg",
    ]
    for path in candidates:
        if path.exists():
            return QUrl.fromLocalFile(str(path)).toString()
    return ""


def _resolve_wallpaper_url() -> str:
    candidates = [
        SCRIPT_DIR / "assets" / "wallpaper-obsidian-gold.jpg",
        Path("/usr/lib/nuka/installer-gui/assets/wallpaper-obsidian-gold.jpg"),
        SCRIPT_DIR.parent / "docs" / "design" / "installer" / "00-wallpaper-obsidian-gold.jpg",
    ]
    for path in candidates:
        if path.exists():
            return QUrl.fromLocalFile(str(path)).toString()
    return ""


def _resolve_backend_cmd() -> list[str]:
    if shutil.which("nuka-installer"):
        return ["nuka-installer"]
    dev_bin = SCRIPT_DIR.parent / "target" / "debug" / (
        "nuka-installer.exe" if os.name == "nt" else "nuka-installer"
    )
    if dev_bin.exists():
        return [str(dev_bin)]
    return ["cargo", "run", "--quiet", "-p", "nuka-installer", "--"]


def _resolve_fonts() -> tuple[str, str]:
    # On Windows offscreen/dev preview, ensure standard system fonts are registered
    if os.name == "nt":
        win_fonts = Path(os.environ.get("WINDIR", r"C:\Windows")) / "Fonts"
        for ttf in ("segoeui.ttf", "segoeuib.ttf", "seguisb.ttf", "consola.ttf", "arial.ttf"):
            p = win_fonts / ttf
            if p.exists():
                QFontDatabase.addApplicationFont(str(p))

    available = set(QFontDatabase.families())
    ui_font = next(
        (f for f in ("Inter", "Inter Variable", "Segoe UI", "Cantarell", "Noto Sans", "Arial") if f in available),
        QGuiApplication.font().family(),
    )
    mono_font = next(
        (f for f in ("JetBrainsMono Nerd Font", "JetBrains Mono", "Consolas", "DejaVu Sans Mono", "Courier New") if f in available),
        ui_font,
    )
    return ui_font, mono_font


def _resolve_quirks_args() -> list[str]:
    for path in (
        Path("/usr/share/nuka/hardware/quirks.toml"),
        SCRIPT_DIR.parent / "hardware" / "quirks.toml",
    ):
        if path.exists():
            return ["--quirks", str(path)]
    return []


def _read_linux_cpu_model() -> str:
    cpuinfo = Path("/proc/cpuinfo")
    if not cpuinfo.exists():
        return ""
    try:
        for line in cpuinfo.read_text(encoding="utf-8", errors="ignore").splitlines():
            if line.lower().startswith("model name"):
                _, _, val = line.partition(":")
                cleaned = " ".join(val.strip().split())
                if cleaned:
                    return cleaned
    except OSError:
        pass
    return ""


def _probe_network_text(is_online: bool) -> tuple[str, str]:
    if shutil.which("nmcli"):
        try:
            proc = subprocess.run(
                ["nmcli", "-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "dev"],
                capture_output=True,
                text=True,
                timeout=4,
                check=False,
            )
            for raw in proc.stdout.splitlines():
                parts = raw.split(":")
                if len(parts) < 4:
                    continue
                dev, kind, state, conn = parts[0], parts[1], parts[2], parts[3]
                if state == "connected":
                    if kind == "wifi":
                        return (f"Online · Wi-Fi", f"Wi-Fi · {conn or dev} connected")
                    if kind == "ethernet":
                        return ("Online · Wired", f"Wired Ethernet · {dev} connected")
                    return ("Online", f"{kind} · {dev} connected")
        except Exception:  # noqa: BLE001
            pass

    if is_online:
        return ("Online · Wired", "Active network connection ready")
    return ("Offline", "No active network — configure Wi-Fi to continue")


def _humanize_quirk_title(quirk_id: str) -> str:
    known = {
        "amd-edp-psr-flicker": "AMD eDP PSR Flicker Mitigation",
        "intel-xe-psr-flicker": "Intel Xe Panel Self-Refresh Mitigation",
    }
    if quirk_id in known:
        return known[quirk_id]
    return " ".join(part.upper() if len(part) <= 3 else part.capitalize() for part in quirk_id.split("-"))


class InstallerBridge(QObject):
    preflightChanged = Signal()
    hardwarePlanChanged = Signal()
    wifiNetworksChanged = Signal()
    wifiStatusChanged = Signal()
    installingChanged = Signal()
    installProgressChanged = Signal()
    installLogAppended = Signal(str)
    installFinished = Signal(bool, str)
    validationErrorChanged = Signal()
    clockChanged = Signal()

    def __init__(self, force_dry_run: bool = False) -> None:
        super().__init__()
        self._backend = _resolve_backend_cmd()
        self._quirks_args = _resolve_quirks_args()
        self._logo_url = _resolve_logo_url()
        self._wallpaper_url = _resolve_wallpaper_url()
        self._icons_dir = SCRIPT_DIR / "icons"
        self._ui_font, self._mono_font = _resolve_fonts()

        self._is_uefi = True
        self._network_online = False
        self._network_summary = "Offline"
        self._network_detail = "Checking network interfaces..."
        self._is_linux_live = sys.platform.startswith("linux")
        self._dry_run = force_dry_run or not self._is_linux_live
        self._disks: list[dict] = []
        self._hardware: dict = {}
        self._hardware_plan: dict = {}
        self._quirks: list[dict] = []
        self._subvolumes: list[dict] = []
        self._wifi_networks: list[dict] = []
        self._wifi_status = ""
        self._validation_error = ""

        self._cpu_headline = "Detecting processor..."
        self._cpu_detail = ""
        self._gpu_headline = "Detecting graphics..."
        self._gpu_detail = ""
        self._chassis_headline = "Detecting chassis..."
        self._chassis_detail = ""

        self._installing = False
        self._install_percent = 0
        self._current_stage_index = 0
        self._current_stage_title = "Ready to install"
        self._install_log_lines: list[str] = []
        self._install_ok = False
        self._install_done = False

        self._proc: QProcess | None = None
        self._plan_tmp_path: Path | None = None
        self._stdout_buf = ""

        self._clock_text = datetime.now().strftime("%a %H:%M")
        self._clock_timer = QTimer(self)
        self._clock_timer.setInterval(15_000)
        self._clock_timer.timeout.connect(self._update_clock)
        self._clock_timer.start()

        self.refreshPreflight()

    def _update_clock(self) -> None:
        now_txt = datetime.now().strftime("%a %H:%M")
        if now_txt != self._clock_text:
            self._clock_text = now_txt
            self.clockChanged.emit()

    @Property(str, notify=clockChanged)
    def clockText(self) -> str:
        return self._clock_text

    @Property(str, constant=True)
    def logoUrl(self) -> str:
        return self._logo_url

    @Property(str, constant=True)
    def wallpaperUrl(self) -> str:
        return self._wallpaper_url

    @Property(str, constant=True)
    def uiFont(self) -> str:
        return self._ui_font

    @Property(str, constant=True)
    def monoFont(self) -> str:
        return self._mono_font

    @Slot(str, result=str)
    def iconUrl(self, name: str) -> str:
        path = self._icons_dir / f"{name}.svg"
        if path.exists():
            return QUrl.fromLocalFile(str(path)).toString()
        return ""

    @Property(bool, notify=preflightChanged)
    def isUefi(self) -> bool:
        return self._is_uefi

    @Property(bool, notify=preflightChanged)
    def networkOnline(self) -> bool:
        return self._network_online

    @Property(str, notify=preflightChanged)
    def networkSummary(self) -> str:
        return self._network_summary

    @Property(str, notify=preflightChanged)
    def networkDetail(self) -> str:
        return self._network_detail

    @Property(bool, notify=preflightChanged)
    def isLinuxLive(self) -> bool:
        return self._is_linux_live

    @Property(bool, notify=preflightChanged)
    def dryRun(self) -> bool:
        return self._dry_run

    @Slot(bool)
    def setDryRun(self, enabled: bool) -> None:
        if not self._is_linux_live:
            enabled = True
        if self._dry_run != enabled:
            self._dry_run = enabled
            self.preflightChanged.emit()

    @Property("QVariantList", notify=preflightChanged)
    def disks(self) -> list[dict]:
        return self._disks

    @Property("QVariantMap", notify=preflightChanged)
    def hardware(self) -> dict:
        return self._hardware

    @Property("QVariantMap", notify=hardwarePlanChanged)
    def hardwarePlan(self) -> dict:
        return self._hardware_plan

    @Property(str, notify=hardwarePlanChanged)
    def cpuHeadline(self) -> str:
        return self._cpu_headline

    @Property(str, notify=hardwarePlanChanged)
    def cpuDetail(self) -> str:
        return self._cpu_detail

    @Property(str, notify=hardwarePlanChanged)
    def gpuHeadline(self) -> str:
        return self._gpu_headline

    @Property(str, notify=hardwarePlanChanged)
    def gpuDetail(self) -> str:
        return self._gpu_detail

    @Property(str, notify=hardwarePlanChanged)
    def chassisHeadline(self) -> str:
        return self._chassis_headline

    @Property(str, notify=hardwarePlanChanged)
    def chassisDetail(self) -> str:
        return self._chassis_detail

    @Property("QVariantList", notify=preflightChanged)
    def quirks(self) -> list[dict]:
        return self._quirks

    @Property("QVariantList", notify=preflightChanged)
    def subvolumes(self) -> list[dict]:
        return self._subvolumes

    @Property("QVariantList", notify=wifiNetworksChanged)
    def wifiNetworks(self) -> list[dict]:
        return self._wifi_networks

    @Property(str, notify=wifiStatusChanged)
    def wifiStatus(self) -> str:
        return self._wifi_status

    @Property(str, notify=validationErrorChanged)
    def validationError(self) -> str:
        return self._validation_error

    @Property(bool, notify=installingChanged)
    def installing(self) -> bool:
        return self._installing

    @Property(bool, notify=installingChanged)
    def installDone(self) -> bool:
        return self._install_done

    @Property(bool, notify=installingChanged)
    def installOk(self) -> bool:
        return self._install_ok

    @Property(int, notify=installProgressChanged)
    def installPercent(self) -> int:
        return self._install_percent

    @Property(int, notify=installProgressChanged)
    def currentStageIndex(self) -> int:
        return self._current_stage_index

    @Property(str, notify=installProgressChanged)
    def currentStageTitle(self) -> str:
        return self._current_stage_title

    @Property(str, notify=installProgressChanged)
    def installLogText(self) -> str:
        return "\n".join(self._install_log_lines)

    def _compute_hardware_cards(self) -> None:
        hw = self._hardware or {}
        plan = self._hardware_plan or {}
        pkgs = set(plan.get("packages") or [])
        params = list(plan.get("kernel_params") or [])
        services = list(plan.get("systemd_services") or [])

        vendor = str(hw.get("cpu_vendor", "unknown")).lower()
        cpu_model = _read_linux_cpu_model()
        if cpu_model:
            self._cpu_headline = cpu_model[:34]
        elif vendor == "amd":
            self._cpu_headline = "AMD x86_64 Processor"
        elif vendor == "intel":
            self._cpu_headline = "Intel x86_64 Processor"
        else:
            self._cpu_headline = "Generic x86_64 CPU"

        cpu_bits: list[str] = []
        if "amd-ucode" in pkgs:
            cpu_bits.append("amd-ucode")
        if "intel-ucode" in pkgs:
            cpu_bits.append("intel-ucode")
        for p in params:
            if "pstate" in p:
                cpu_bits.append(p)
        self._cpu_detail = " · ".join(cpu_bits) if cpu_bits else "Generic microcode"

        gpus = list(hw.get("gpus") or [])
        if gpus:
            primary = gpus[0]
            g_vendor = str(primary.get("vendor", "")).lower()
            g_drv = str(primary.get("kernel_driver", "drm"))
            vendor_name = {
                "amd": "AMD Radeon",
                "intel": "Intel Graphics",
                "nvidia": "NVIDIA GPU",
                "vmware": "VMware SVGA",
                "virtio": "VirtIO GPU",
            }.get(g_vendor, g_vendor.upper() or "Display")
            self._gpu_headline = f"{vendor_name} ({g_drv})"
            if len(gpus) > 1:
                self._gpu_headline += f" +{len(gpus) - 1}"
        else:
            self._gpu_headline = "Framebuffer / KMS"

        gpu_bits = [p for p in ("mesa", "vulkan-radeon", "vulkan-intel", "vulkan-swrast", "nvidia-open") if p in pkgs]
        self._gpu_detail = " · ".join(gpu_bits[:2]) if gpu_bits else "mesa"

        is_vm = bool(hw.get("is_vm", False))
        has_bat = bool(hw.get("has_battery", False))
        hyper = str(hw.get("hypervisor", "none"))
        if is_vm:
            hyper_name = {
                "vmware": "VMware",
                "qemu_kvm": "QEMU / KVM",
                "virtualbox": "VirtualBox",
                "hyper_v": "Hyper-V",
            }.get(hyper, hyper.upper())
            self._chassis_headline = f"Virtual Machine · {hyper_name}"
        elif has_bat:
            self._chassis_headline = "Laptop · Bare Metal"
        else:
            self._chassis_headline = "Desktop · Bare Metal"

        if "open-vm-tools" in pkgs:
            self._chassis_detail = "open-vm-tools · vmtoolsd"
        elif "power-profiles-daemon" in pkgs:
            self._chassis_detail = "power-profiles-daemon"
        elif services:
            self._chassis_detail = " · ".join(services[:2])
        else:
            self._chassis_detail = "Standard ACPI"

    @Slot()
    def refreshPreflight(self) -> None:
        cmd = [*self._backend, *self._quirks_args, "api", "preflight"]
        try:
            proc = subprocess.run(cmd, capture_output=True, text=True, check=True, timeout=15)
            data = json.loads(proc.stdout)
        except Exception as exc:  # noqa: BLE001
            self._validation_error = f"Preflight probe failed: {exc}"
            self.validationErrorChanged.emit()
            return

        pf = data.get("preflight", {})
        self._is_uefi = bool(pf.get("is_uefi", True))
        self._network_online = bool(pf.get("network_online", False))
        self._network_summary, self._network_detail = _probe_network_text(self._network_online)

        self._disks = []
        for d in pf.get("disks", []):
            sz = int(d.get("size_bytes", 0))
            d_copy = dict(d)
            d_copy["size_gib"] = f"{sz / (1024**3):.1f} GiB"
            d_copy["basename"] = Path(str(d.get("path", ""))).name
            transport = str(d.get("transport", "disk")).upper()
            parts = d.get("partitions") or []
            if parts:
                part_tags = []
                for p in parts[:3]:
                    lbl = p.get("label") or p.get("name") or "part"
                    fs = p.get("fstype")
                    part_tags.append(f"{lbl} ({fs})" if fs else str(lbl))
                if len(parts) > 3:
                    part_tags.append(f"+{len(parts) - 3}")
                d_copy["subtitle"] = f"{d_copy['size_gib']} · {transport} · Existing: {', '.join(part_tags)}"
            else:
                d_copy["subtitle"] = f"{d_copy['size_gib']} · {transport} · Clean disk · Automatic GPT + Btrfs"
            self._disks.append(d_copy)

        self._hardware = pf.get("hardware", {})
        self._hardware_plan = data.get("hardware_plan", {})
        raw_quirks = data.get("quirks", {}).get("quirks", [])
        self._quirks = [
            {**q, "title": _humanize_quirk_title(str(q.get("id", "quirk")))}
            for q in raw_quirks
        ]
        self._subvolumes = data.get("subvolumes", [])
        self._compute_hardware_cards()
        self._validation_error = ""
        self.preflightChanged.emit()
        self.hardwarePlanChanged.emit()
        self.validationErrorChanged.emit()

    @Slot(str)
    def updateQuirks(self, enabled_csv: str) -> None:
        cmd = [
            *self._backend,
            *self._quirks_args,
            "api",
            "resolve-hardware",
            "--quirks-enabled",
            enabled_csv,
        ]
        try:
            proc = subprocess.run(cmd, capture_output=True, text=True, check=True, timeout=10)
            self._hardware_plan = json.loads(proc.stdout)
            self._compute_hardware_cards()
            self.hardwarePlanChanged.emit()
        except Exception as exc:  # noqa: BLE001
            self._validation_error = f"Hardware resolution error: {exc}"
            self.validationErrorChanged.emit()

    @Slot()
    def scanWifi(self) -> None:
        if not shutil.which("nmcli"):
            self._wifi_status = "nmcli unavailable (preview mode or wired Ethernet)"
            self.wifiStatusChanged.emit()
            return
        self._wifi_status = "Scanning Wi-Fi networks..."
        self.wifiStatusChanged.emit()
        try:
            proc = subprocess.run(
                ["nmcli", "-t", "-f", "SSID,SIGNAL,SECURITY", "dev", "wifi", "list", "--rescan", "yes"],
                capture_output=True,
                text=True,
                timeout=12,
                check=False,
            )
            seen: set[str] = set()
            nets: list[dict] = []
            for raw in proc.stdout.splitlines():
                parts = raw.split(":")
                if len(parts) >= 3 and parts[0] and parts[0] not in seen:
                    seen.add(parts[0])
                    nets.append({"ssid": parts[0], "signal": parts[1], "security": parts[2] or "Open"})
            self._wifi_networks = nets[:12]
            self._wifi_status = f"Found {len(self._wifi_networks)} network(s)"
        except Exception as exc:  # noqa: BLE001
            self._wifi_status = f"Wi-Fi scan failed: {exc}"
        self.wifiNetworksChanged.emit()
        self.wifiStatusChanged.emit()

    @Slot(str, str)
    def connectWifi(self, ssid: str, password: str) -> None:
        if not ssid.strip():
            return
        if not shutil.which("nmcli"):
            self._wifi_status = "nmcli unavailable"
            self.wifiStatusChanged.emit()
            return
        args = ["nmcli", "dev", "wifi", "connect", ssid.strip()]
        if password:
            args.extend(["password", password])
        try:
            proc = subprocess.run(args, capture_output=True, text=True, timeout=25, check=False)
            if proc.returncode == 0:
                self._wifi_status = f"Connected to {ssid.strip()}"
                self.refreshPreflight()
            else:
                self._wifi_status = (proc.stderr or proc.stdout or "Connection failed").strip()
        except Exception as exc:  # noqa: BLE001
            self._wifi_status = f"Connect error: {exc}"
        self.wifiStatusChanged.emit()

    @Slot("QVariantMap", result=str)
    def buildPlanPreviewJson(self, form: dict) -> str:
        plan = self._assemble_plan_dict(form, redact_secrets=True)
        return json.dumps(plan, indent=2)

    @Slot("QVariantMap", result=bool)
    def startInstallation(self, form: dict) -> bool:
        if self._installing:
            return False

        plan = self._assemble_plan_dict(form, redact_secrets=False)
        tmp_dir = Path(os.environ.get("XDG_RUNTIME_DIR") or tempfile.gettempdir())
        tmp_dir.mkdir(parents=True, exist_ok=True)
        plan_file = tmp_dir / f"nuka-install-plan-{os.getpid()}.json"
        plan_file.write_text(json.dumps(plan), encoding="utf-8")
        if os.name != "nt":
            os.chmod(plan_file, stat.S_IRUSR | stat.S_IWUSR)

        val_cmd = [*self._backend, *self._quirks_args, "api", "validate-plan", "--plan-file", str(plan_file)]
        val_proc = subprocess.run(val_cmd, capture_output=True, text=True, check=False, timeout=15)
        if val_proc.returncode != 0:
            try:
                err_obj = json.loads(val_proc.stdout)
                self._validation_error = str(err_obj.get("error") or val_proc.stderr or "Plan validation failed")
            except Exception:  # noqa: BLE001
                self._validation_error = (val_proc.stderr or val_proc.stdout or "Plan validation failed").strip()
            self._cleanup_plan_file(plan_file)
            self.validationErrorChanged.emit()
            return False

        self._validation_error = ""
        self.validationErrorChanged.emit()

        self._plan_tmp_path = plan_file
        self._installing = True
        self._install_done = False
        self._install_ok = False
        self._install_percent = 2
        self._current_stage_index = 1
        self._current_stage_title = "Preparing deterministic 10-stage installation..."
        self._install_log_lines = []
        self._stdout_buf = ""
        self.installingChanged.emit()
        self.installProgressChanged.emit()

        proc = QProcess(self)
        proc.setProcessChannelMode(QProcess.ProcessChannelMode.SeparateChannels)
        proxy_url = str(form.get("installProxy", "")).strip()
        if proxy_url:
            env = QProcessEnvironment.systemEnvironment()
            for key in ("http_proxy", "https_proxy", "HTTP_PROXY", "HTTPS_PROXY", "all_proxy", "ALL_PROXY"):
                env.insert(key, proxy_url)
            proc.setProcessEnvironment(env)
        proc.readyReadStandardOutput.connect(self._on_stdout_ready)
        proc.readyReadStandardError.connect(self._on_stderr_ready)
        proc.finished.connect(self._on_proc_finished)
        self._proc = proc

        prog = self._backend[0]
        args = [*self._backend[1:], *self._quirks_args, "api", "execute", "--plan-file", str(plan_file)]
        proc.start(prog, args)
        return True

    def _assemble_plan_dict(self, form: dict, *, redact_secrets: bool) -> dict:
        disk_idx = int(form.get("diskIndex", 0))
        disk_obj = self._disks[disk_idx] if 0 <= disk_idx < len(self._disks) else {}
        target_disk = str(disk_obj.get("path", "/dev/nvme0n1"))
        disk_size = disk_obj.get("size_bytes")

        encrypt = bool(form.get("encrypt", False))
        passphrase = "***" if redact_secrets else str(form.get("luksPassphrase", ""))
        encryption: dict = (
            {"type": "luks2", "cipher": "aes-xts-plain64", "pbkdf": "argon2id", "passphrase": passphrase}
            if encrypt
            else {"type": "none"}
        )

        zram = bool(form.get("zram", True))
        swap: dict = {"type": "zram", "fraction": 0.5, "max_mib": 16384} if zram else {"type": "none"}

        return {
            "target_disk": target_disk,
            "target_disk_size_bytes": disk_size,
            "partition_mode": "wipe-and-install",
            "esp_size_mib": int(form.get("espSizeMib", 2048)),
            "encryption": encryption,
            "swap": swap,
            "hostname": str(form.get("hostname", "nukaos")).strip(),
            "timezone": str(form.get("timezone", "Asia/Shanghai")).strip(),
            "locale": str(form.get("locale", "en_US.UTF-8")).strip(),
            "mirror_country": str(form.get("mirrorCountry", "CN")).strip(),
            "user": {
                "username": str(form.get("username", "nuka")).strip(),
                "password": "***" if redact_secrets else str(form.get("password", "")),
                "groups": ["wheel", "nuka-proxy", "video", "render", "input"],
            },
            "hardware_plan": self._hardware_plan,
            "enable_limine_snapper_overlay": bool(form.get("limineOverlay", True)),
            "dry_run": self._dry_run,
        }

    def _on_stdout_ready(self) -> None:
        if self._proc is None:
            return
        chunk = bytes(self._proc.readAllStandardOutput()).decode("utf-8", errors="replace")
        self._stdout_buf += chunk
        while "\n" in self._stdout_buf:
            line, self._stdout_buf = self._stdout_buf.split("\n", 1)
            line = line.strip()
            if not line:
                continue
            self._handle_ndjson_line(line)

    def _on_stderr_ready(self) -> None:
        if self._proc is None:
            return
        chunk = bytes(self._proc.readAllStandardError()).decode("utf-8", errors="replace").strip()
        if chunk:
            for ln in chunk.splitlines():
                self._append_log(f"[stderr] {ln}")

    def _handle_ndjson_line(self, raw: str) -> None:
        try:
            obj = json.loads(raw)
        except json.JSONDecodeError:
            self._append_log(raw)
            return

        kind = obj.get("type")
        if kind == "event":
            self._current_stage_index = int(obj.get("stage_index", self._current_stage_index))
            self._current_stage_title = str(obj.get("stage_title", self._current_stage_title))
            self._install_percent = int(obj.get("percent", self._install_percent))
            msg = str(obj.get("message", ""))
            self._append_log(msg)
        elif kind == "result":
            self._install_ok = bool(obj.get("ok", False))
            if self._install_ok:
                self._install_percent = 100
                self._current_stage_title = (
                    "Dry-Run Simulation Complete (10/10 stages)"
                    if obj.get("dry_run")
                    else "Installation Complete — Ready to Reboot"
                )
            else:
                err = str(obj.get("error") or "Installation failed")
                self._current_stage_title = f"Failed: {err}"
                self._append_log(f"[ERROR] {err}")
            self.installProgressChanged.emit()

    def _append_log(self, line: str) -> None:
        self._install_log_lines.append(line)
        self.installLogAppended.emit(line)
        self.installProgressChanged.emit()

    def _on_proc_finished(self, exit_code: int, _exit_status: QProcess.ExitStatus) -> None:
        self._on_stdout_ready()
        if self._plan_tmp_path is not None:
            self._cleanup_plan_file(self._plan_tmp_path)
            self._plan_tmp_path = None
        self._installing = False
        self._install_done = True
        if exit_code == 0:
            self._install_ok = True
        self.installingChanged.emit()
        self.installFinished.emit(self._install_ok, self._current_stage_title)

    @staticmethod
    def _cleanup_plan_file(path: Path) -> None:
        try:
            path.unlink(missing_ok=True)
        except OSError:
            pass

    @Slot()
    def rebootSystem(self) -> None:
        if self._dry_run or not self._is_linux_live:
            QGuiApplication.quit()
            return
        subprocess.Popen(["systemctl", "reboot"])  # noqa: S603, S607

    @Slot()
    def poweroffSystem(self) -> None:
        if self._dry_run or not self._is_linux_live:
            QGuiApplication.quit()
            return
        subprocess.Popen(["systemctl", "poweroff"])  # noqa: S603, S607

    @Slot(str)
    def applyTimezonePreview(self, tz: str) -> None:
        tz = tz.strip()
        if not tz or not self._is_linux_live or not shutil.which("timedatectl"):
            return
        try:
            subprocess.run(["timedatectl", "set-timezone", tz], capture_output=True, timeout=4, check=False)
            self._update_clock()
        except Exception:  # noqa: BLE001
            pass

    @Slot()
    def exitToShell(self) -> None:
        QGuiApplication.quit()


def main() -> int:
    force_dry = "--dry-run" in sys.argv
    verify_qml = "--verify-qml" in sys.argv
    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")

    app = QGuiApplication(sys.argv)
    app.setApplicationName("NukaOS Installer")
    app.setOrganizationName("NukaOS")

    bridge = InstallerBridge(force_dry_run=force_dry or verify_qml)
    app.setFont(QFont(bridge.uiFont, 10))
    engine = QQmlApplicationEngine()
    qml_warnings: list[str] = []
    engine.warnings.connect(lambda ws: qml_warnings.extend(w.toString() for w in ws))
    engine.rootContext().setContextProperty("installer", bridge)
    qml_path = SCRIPT_DIR / "qml" / "Main.qml"
    engine.load(QUrl.fromLocalFile(str(qml_path)))

    if not engine.rootObjects():
        print(f"Failed to load QML: {qml_path}", file=sys.stderr)
        for w in qml_warnings:
            print(f"  QML warning: {w}", file=sys.stderr)
        return 1

    if verify_qml:
        if qml_warnings:
            for w in qml_warnings:
                print(f"QML warning: {w}", file=sys.stderr)
            return 1
        print("QML verification passed: 0 warnings, root ApplicationWindow instantiated.")
        return 0

    return app.exec()


if __name__ == "__main__":
    sys.exit(main())
