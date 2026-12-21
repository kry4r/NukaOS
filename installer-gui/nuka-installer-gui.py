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
        SCRIPT_DIR / "assets" / "nuka-logo-3d-dark.png",
        Path("/usr/lib/nuka/installer-gui/assets/nuka-logo-3d-dark.png"),
        Path("/usr/share/nuka/logo/nuka-logo-3d-dark.png"),
        SCRIPT_DIR.parent / "assets" / "logo" / "nuka-logo-3d-dark.png",
        Path("/usr/share/pixmaps/nukaos.svg"),
        SCRIPT_DIR.parent / "assets" / "logo" / "nuka-logo.svg",
    ]
    for path in candidates:
        if path.exists():
            return QUrl.fromLocalFile(str(path)).toString()
    return ""


def _resolve_flat_logo_url() -> str:
    candidates = [
        SCRIPT_DIR / "assets" / "nuka-logo-flat-dark.svg",
        Path("/usr/lib/nuka/installer-gui/assets/nuka-logo-flat-dark.svg"),
        Path("/usr/share/nuka/logo/nuka-logo-flat-dark.svg"),
        SCRIPT_DIR.parent / "assets" / "logo" / "nuka-logo-flat-dark.svg",
    ]
    for path in candidates:
        if path.exists():
            return QUrl.fromLocalFile(str(path)).toString()
    return _resolve_logo_url()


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
    # On Windows offscreen/dev preview, register standard Latin + CJK system fonts so both
    # English and Chinese preview renders produce crisp glyphs under QT_QPA_PLATFORM=offscreen.
    if os.name == "nt":
        win_fonts = Path(os.environ.get("WINDIR", r"C:\Windows")) / "Fonts"
        for ttf in (
            "segoeui.ttf",
            "segoeuib.ttf",
            "seguisb.ttf",
            "consola.ttf",
            "arial.ttf",
            "msyh.ttc",
            "msyhbd.ttc",
        ):
            p = win_fonts / ttf
            if p.exists():
                QFontDatabase.addApplicationFont(str(p))

        available = set(QFontDatabase.families())
        ui_font = next(
            (f for f in ("Inter", "Inter Variable", "Segoe UI", "Microsoft YaHei UI", "Arial") if f in available),
            QGuiApplication.font().family(),
        )
        mono_font = next(
            (f for f in ("JetBrains Mono", "JetBrainsMono Nerd Font", "Consolas", "Courier New") if f in available),
            ui_font,
        )
        cjk_fallbacks = [f for f in ("Microsoft YaHei UI", "Microsoft YaHei", "SimHei") if f in available]
        if cjk_fallbacks:
            QFont.insertSubstitutions(ui_font, cjk_fallbacks)
            QFont.insertSubstitutions(mono_font, cjk_fallbacks)
        return ui_font, mono_font

    # On Linux Live ISO, avoid calling QFontDatabase.families() synchronously before window
    # creation (which forces fontconfig to walk every font directory over optical/squashfs I/O).
    # /etc/fonts/local.conf guarantees crisp Inter + JetBrains Mono + CJK fallback resolution.
    return "Inter", "JetBrains Mono"


_PACKAGE_METADATA: dict[str, tuple[str, str, str, str, int]] = {
    "linux": ("Kernel", "内核", "Mainline Arch Linux kernel", "主线 Arch Linux 内核", 10),
    "linux-lts": ("Kernel", "内核", "Long-term support fallback kernel", "长期支持 LTS 备用内核", 11),
    "linux-headers": ("Kernel", "内核", "Kernel headers for DKMS modules", "内核头文件（DKMS 模块编译）", 12),
    "linux-lts-headers": ("Kernel", "内核", "LTS kernel module headers", "LTS 内核头文件", 13),
    "linux-cachyos": ("Kernel", "内核", "CachyOS x86-64-v3 performance kernel", "CachyOS x86-64-v3 性能优化内核", 14),
    "linux-cachyos-headers": ("Kernel", "内核", "CachyOS kernel headers for DKMS", "CachyOS 内核头文件（DKMS）", 15),
    "scx-scheds": ("Scheduler", "调度器", "sched_ext BPF desktop/gaming schedulers", "sched_ext BPF 桌面/游戏调度器", 16),
    "scx-tools": ("Scheduler", "调度器", "scx_loader dynamic scheduler manager", "scx_loader 动态调度器管理器", 17),
    "cachyos-keyring": ("Repo", "软件源", "CachyOS x86-64-v3 signing keyring", "CachyOS x86-64-v3 密钥环", 18),
    "amd-ucode": ("Microcode", "微码", "AMD CPU security & stability microcode", "AMD 处理器安全与稳定性微码", 20),
    "intel-ucode": ("Microcode", "微码", "Intel CPU security & stability microcode", "Intel 处理器安全与稳定性微码", 21),
    "mesa": ("Graphics", "显卡", "OpenGL / Wayland core userspace graphics stack", "OpenGL / Wayland 核心图形栈", 30),
    "vulkan-radeon": ("Graphics", "显卡", "AMD RADV Vulkan driver", "AMD RADV Vulkan 驱动", 31),
    "vulkan-intel": ("Graphics", "显卡", "Intel ANV Vulkan driver", "Intel ANV Vulkan 驱动", 32),
    "vulkan-swrast": ("Graphics", "显卡", "Mesa Lavapipe software Vulkan fallback (VM)", "Mesa Lavapipe 软件 Vulkan 渲染（虚拟机）", 33),
    "nvidia-open": ("Graphics", "显卡", "NVIDIA open kernel GPU modules", "NVIDIA 开源内核显卡模块", 34),
    "nvidia-open-dkms": ("Graphics", "显卡", "NVIDIA open kernel GPU modules (DKMS)", "NVIDIA 开源内核显卡模块 (DKMS)", 34),
    "nvidia-utils": ("Graphics", "显卡", "NVIDIA Wayland / Vulkan userspace libraries", "NVIDIA Wayland / Vulkan 用户态驱动", 35),
    "libva-mesa-driver": ("Video", "视频", "AMD VA-API hardware video decode/encode", "AMD VA-API 硬件视频编解码", 36),
    "intel-media-driver": ("Video", "视频", "Intel VA-API hardware video acceleration", "Intel VA-API 硬件视频加速", 37),
    "vpl-gpu-rt": ("Video", "视频", "Intel oneVPL AV1/HEVC hardware media runtime", "Intel oneVPL AV1/HEVC 硬件媒体运行时", 38),
    "libva-utils": ("Video", "视频", "VA-API hardware decode diagnostics (`vainfo`)", "VA-API 硬件解码诊断工具 (`vainfo`)", 39),
    "intel-compute-runtime": ("NPU/Compute", "AI 计算", "Intel OpenCL / Level Zero GPU & NPU runtime", "Intel OpenCL / Level Zero 核显与 NPU 运行时", 44),
    "level-zero-loader": ("NPU/Compute", "AI 计算", "oneAPI Level Zero compute loader", "oneAPI Level Zero 计算加载器", 45),
    "gamemode": ("Gaming", "游戏", "Feral GameMode CPU/X3D gaming optimizer", "GameMode 处理器与 X3D 游戏性能调度", 46),
    "open-vm-tools": ("VM", "虚拟化", "VMware guest integration & display sync", "VMware 虚拟机增强工具与分辨率同步", 40),
    "gtkmm3": ("VM", "虚拟化", "VMware clipboard & drag-and-drop UI toolkit", "VMware 剪贴板与自适应分辨率依赖库", 41),
    "qemu-guest-agent": ("VM", "虚拟化", "QEMU/KVM host-guest integration agent", "QEMU/KVM 虚拟机通信代理", 42),
    "linux-firmware": ("Firmware", "固件", "Wi-Fi, Bluetooth, GPU & NVMe firmware blobs", "网卡、蓝牙、显卡与硬件固件合集", 50),
    "sof-firmware": ("Audio", "音频", "Sound Open Firmware for modern laptops", "现代笔记本集成声卡 SOF 固件", 55),
    "alsa-ucm-conf": ("Audio", "音频", "ALSA Use Case Manager audio routing profiles", "ALSA 声卡通道与麦克风路由配置", 56),
    "power-profiles-daemon": ("Power", "电源", "Dynamic power mode switcher (Balanced/Perf)", "动态功耗模式管理（均衡/性能/节能）", 60),
    "thermald": ("Power", "电源", "Intel active thermal & DPTF daemon", "Intel 主动温控与功耗调度守护进程", 61),
    "networkmanager": ("Network", "网络", "Wired Ethernet & Wi-Fi network manager", "有线与无线网络管理服务", 70),
    "bluez": ("Bluetooth", "蓝牙", "Linux Bluetooth protocol stack", "Linux 蓝牙核心协议栈", 80),
    "bluez-utils": ("Bluetooth", "蓝牙", "Bluetooth CLI tools & pairing utilities", "蓝牙命令行与配对工具集", 81),
    "base-devel": ("Workstation", "开发工作站", "GNU build toolchain (gcc/make/pkgconf)", "基础编译工具链", 84),
    "cmake": ("Workstation", "开发工作站", "Cross-platform build system generator", "CMake 构建系统", 85),
    "ninja": ("Workstation", "开发工作站", "High-speed incremental build runner", "Ninja 高速并行构建工具", 85),
    "docker": ("Container", "容器", "Docker container engine", "Docker 容器运行时", 86),
    "docker-compose": ("Container", "容器", "Multi-container Docker Compose plugin", "Docker Compose 编排插件", 86),
    "distrobox": ("Container", "容器", "Rootless Linux distro containers (Ubuntu/Fedora)", "Distrobox 隔离发行版容器（Ubuntu/Fedora 等）", 87),
    "cuda": ("AI Compute", "GPU 算力", "NVIDIA CUDA toolkit & compiler", "NVIDIA CUDA 工具包与编译器", 88),
    "cudnn": ("AI Compute", "GPU 算力", "NVIDIA cuDNN deep-learning primitives", "NVIDIA cuDNN 深度学习加速库", 88),
    "nvidia-container-toolkit": ("AI Compute", "GPU 算力", "NVIDIA CDI GPU passthrough for Docker/Distrobox", "NVIDIA 容器 GPU 透传 CDI 运行时", 89),
}


def _describe_package(pkg: str) -> dict:
    if pkg in _PACKAGE_METADATA:
        cat_en, cat_zh, desc_en, desc_zh, prio = _PACKAGE_METADATA[pkg]
    elif "vulkan" in pkg or "mesa" in pkg or "nvidia" in pkg or "xf86" in pkg:
        cat_en, cat_zh, desc_en, desc_zh, prio = ("Graphics", "显卡", "Display & GPU acceleration component", "显示与图形加速组件", 39)
    elif "firmware" in pkg:
        cat_en, cat_zh, desc_en, desc_zh, prio = ("Firmware", "固件", "Device hardware firmware package", "硬件设备固件包", 52)
    elif "linux" in pkg:
        cat_en, cat_zh, desc_en, desc_zh, prio = ("Kernel", "内核", "Linux kernel component", "Linux 内核组件", 15)
    else:
        cat_en, cat_zh, desc_en, desc_zh, prio = ("System", "系统", "Hardware-synthesized system package", "按硬件动态装配的系统组件", 90)
    return {
        "name": pkg,
        "category_en": cat_en,
        "category_zh": cat_zh,
        "desc_en": desc_en,
        "desc_zh": desc_zh,
        "priority": prio,
    }


def _split_nmcli_terse(line: str) -> list[str]:
    """Split an `nmcli -t` colon-delimited row while preserving escaped `\\:` sequences."""
    fields: list[str] = []
    buf: list[str] = []
    escaped = False
    for ch in line:
        if escaped:
            buf.append(ch)
            escaped = False
        elif ch == "\\":
            escaped = True
        elif ch == ":":
            fields.append("".join(buf))
            buf.clear()
        else:
            buf.append(ch)
    fields.append("".join(buf))
    return fields


def _probe_nmcli_devices() -> tuple[list[dict], bool, str, str, str]:
    """Query NetworkManager for Ethernet adapters, Wi-Fi radio presence, and summary strings.

    Returns: (wired_adapters, has_wifi, active_mode, summary, detail)
    """
    wired: list[dict] = []
    has_wifi = False
    active_wifi: tuple[str, str] | None = None
    active_wired: tuple[str, str] | None = None

    if not shutil.which("nmcli"):
        # Deterministic preview fixtures for Windows / offscreen visual verification
        demo_wired = [
            {
                "device": "ens33",
                "state": "connected",
                "connection": "Wired connection 1",
                "ipv4": "192.168.122.15/24",
                "connected": True,
                "available": True,
                "subtitle": "Wired connection 1 · IPv4 192.168.122.15/24",
            },
            {
                "device": "enp0s31f6",
                "state": "unavailable",
                "connection": "",
                "ipv4": "",
                "connected": False,
                "available": False,
                "subtitle": "Cable unplugged · Ethernet unavailable",
            },
        ]
        return (demo_wired, True, "wired", "Online · Wired", "Wired Ethernet · ens33 connected")

    try:
        proc = subprocess.run(
            ["nmcli", "-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "dev"],
            capture_output=True,
            text=True,
            timeout=4,
            check=False,
        )
        for raw in proc.stdout.splitlines():
            parts = _split_nmcli_terse(raw)
            if len(parts) < 4:
                continue
            dev, kind, state, conn = parts[0], parts[1], parts[2], parts[3]
            if kind == "wifi":
                has_wifi = True
                if state == "connected" and active_wifi is None:
                    active_wifi = (dev, conn or dev)
            elif kind == "ethernet":
                connected = state == "connected"
                available = state not in ("unavailable", "unmanaged")
                ipv4 = ""
                if connected:
                    ip_proc = subprocess.run(
                        ["nmcli", "-g", "IP4.ADDRESS", "dev", "show", dev],
                        capture_output=True,
                        text=True,
                        timeout=3,
                        check=False,
                    )
                    ipv4 = next((ln.strip() for ln in ip_proc.stdout.splitlines() if ln.strip()), "")
                    if active_wired is None:
                        active_wired = (dev, conn or dev)

                if connected:
                    sub = f"{conn or 'DHCP'} · IPv4 {ipv4}" if ipv4 else f"{conn or 'DHCP'} · Connected"
                elif state == "connecting":
                    sub = "Negotiating DHCP lease..."
                elif available:
                    sub = "Cable connected · Ready to connect"
                else:
                    sub = "Cable unplugged · Link unavailable"

                wired.append(
                    {
                        "device": dev,
                        "state": state,
                        "connection": conn,
                        "ipv4": ipv4,
                        "connected": connected,
                        "available": available,
                        "subtitle": sub,
                    }
                )
    except Exception:  # noqa: BLE001
        pass

    if active_wired:
        return (wired, has_wifi, "wired", "Online · Wired", f"Wired Ethernet · {active_wired[0]} connected")
    if active_wifi:
        return (wired, has_wifi, "wifi", "Online · Wi-Fi", f"Wi-Fi · {active_wifi[1]} connected")
    default_mode = "wifi" if has_wifi else "wired"
    return (wired, has_wifi, default_mode, "Offline", "No active network — choose Wired or Wi-Fi")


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
    wiredAdaptersChanged = Signal()
    wifiStatusChanged = Signal()
    networkActivityChanged = Signal()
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
        self._flat_logo_url = _resolve_flat_logo_url()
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
        self._package_entries: list[dict] = []
        self._quirks: list[dict] = []
        self._optimizations: list[dict] = []
        self._cpu_generation_label = ""
        self._subvolumes: list[dict] = []
        self._wifi_networks: list[dict] = []
        self._wired_adapters: list[dict] = []
        self._has_wifi_adapter = False
        self._active_network_mode = "wired"
        self._wifi_scanning = False
        self._network_busy = False
        self._wifi_status = ""
        self._validation_error = ""

        self._cpu_headline = "Detecting processor..."
        self._cpu_detail = ""
        self._gpu_headline = "Detecting graphics..."
        self._gpu_detail = ""
        self._gpu_pci_fallback = False
        self._chassis_headline = "Detecting chassis..."
        self._chassis_detail = ""

        self._installing = False
        self._install_percent = 0
        self._current_stage_index = 0
        self._current_stage_title = "Ready to install"
        self._install_log_lines: list[str] = []
        self._install_ok = False
        self._install_done = False
        self._result_seen = False

        self._proc: QProcess | None = None
        self._wifi_scan_proc: QProcess | None = None
        self._net_action_proc: QProcess | None = None
        self._net_action_label = ""
        self._plan_tmp_path: Path | None = None
        self._stdout_buf = ""

        self._clock_text = datetime.now().strftime("%a %H:%M")
        self._clock_timer = QTimer(self)
        self._clock_timer.setInterval(15_000)
        self._clock_timer.timeout.connect(self._update_clock)
        self._clock_timer.start()

        self._stage5_timer = QTimer(self)
        self._stage5_timer.setInterval(2_000)
        self._stage5_timer.timeout.connect(self._poll_stage5_progress)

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
    def flatLogoUrl(self) -> str:
        return self._flat_logo_url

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

    @Property("QVariantList", notify=hardwarePlanChanged)
    def packageEntries(self) -> list[dict]:
        return self._package_entries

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

    @Property(bool, notify=hardwarePlanChanged)
    def gpuPciFallback(self) -> bool:
        return self._gpu_pci_fallback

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
    def optimizations(self) -> list[dict]:
        return self._optimizations

    @Property(str, notify=preflightChanged)
    def cpuGenerationLabel(self) -> str:
        return self._cpu_generation_label

    @Property("QVariantList", notify=preflightChanged)
    def subvolumes(self) -> list[dict]:
        return self._subvolumes

    @Property("QVariantList", notify=wifiNetworksChanged)
    def wifiNetworks(self) -> list[dict]:
        return self._wifi_networks

    @Property("QVariantList", notify=wiredAdaptersChanged)
    def wiredAdapters(self) -> list[dict]:
        return self._wired_adapters

    @Property(bool, notify=wiredAdaptersChanged)
    def hasWifiAdapter(self) -> bool:
        return self._has_wifi_adapter

    @Property(str, notify=wiredAdaptersChanged)
    def activeNetworkMode(self) -> str:
        return self._active_network_mode

    @Property(bool, notify=networkActivityChanged)
    def wifiScanning(self) -> bool:
        return self._wifi_scanning

    @Property(bool, notify=networkActivityChanged)
    def networkBusy(self) -> bool:
        return self._network_busy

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

    @Property(str, notify=installProgressChanged)
    def latestLogLine(self) -> str:
        return self._install_log_lines[-1].strip() if self._install_log_lines else ""

    def _compute_hardware_cards(self) -> None:
        hw = self._hardware or {}
        plan = self._hardware_plan or {}
        pkg_list = list(plan.get("packages") or [])
        self._package_entries = sorted(
            (_describe_package(str(p)) for p in pkg_list),
            key=lambda item: (int(item["priority"]), str(item["name"])),
        )
        pkgs = set(pkg_list)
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
        self._gpu_pci_fallback = any(bool(g.get("detected_via_pci_fallback", False)) for g in gpus)
        if gpus:
            primary = gpus[0]
            g_vendor = str(primary.get("vendor", "")).lower()
            raw_drv = primary.get("kernel_driver")
            g_drv = str(raw_drv) if raw_drv else "PCI fallback"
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

        gpu_bits = [
            p
            for p in ("nvidia-open-dkms", "nvidia-open", "vulkan-radeon", "vulkan-intel", "vulkan-swrast", "mesa")
            if p in pkgs
        ]
        if self._gpu_pci_fallback:
            self._gpu_detail = "Detected via PCI fallback · " + (" · ".join(gpu_bits[:2]) if gpu_bits else "mesa")
        else:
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
        self._wired_adapters, self._has_wifi_adapter, self._active_network_mode, nm_sum, nm_det = (
            _probe_nmcli_devices()
        )
        if nm_sum != "Offline":
            self._network_summary, self._network_detail = nm_sum, nm_det
        else:
            self._network_summary, self._network_detail = _probe_network_text(self._network_online)
        self.wiredAdaptersChanged.emit()

        self._disks = []
        for d in pf.get("disks", []):
            sz = int(d.get("size_bytes", 0))
            d_copy = dict(d)
            d_copy["size_gib"] = f"{sz / (1024**3):.1f} GiB"
            d_copy["basename"] = Path(str(d.get("path", ""))).name
            transport = str(d.get("transport", "disk")).upper()
            parts = d.get("partitions") or []
            if parts:
                d_copy["subtitle"] = f"{d_copy['size_gib']} · {transport} · {len(parts)} part(s)"
            else:
                d_copy["subtitle"] = f"{d_copy['size_gib']} · {transport} · Clean"
            d_copy["partition_options"] = [
                {
                    "label": f"/dev/{p.get('name', '')} ({int(p.get('size_bytes', 0)) / (1024**3):.1f}G · {p.get('fstype') or 'raw'})",
                    "value": f"/dev/{p.get('name', '')}",
                }
                for p in parts
                if p.get("name")
            ]
            self._disks.append(d_copy)

        self._hardware = pf.get("hardware", {})
        self._hardware_plan = data.get("hardware_plan", {})
        self._optimizations = list(data.get("optimizations", []) or [])
        self._cpu_generation_label = str(data.get("cpu_generation_label", "") or "")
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
        self.updateHardwareSelections(enabled_csv, "", False)

    @Slot(str, str, bool)
    def updateHardwareSelections(
        self,
        quirks_csv: str,
        optimizations_csv: str,
        optimizations_explicit: bool = True,
    ) -> None:
        cmd = [
            *self._backend,
            *self._quirks_args,
            "api",
            "resolve-hardware",
            f"--quirks-enabled={quirks_csv}",
        ]
        if optimizations_explicit:
            cmd.extend([f"--optimizations-enabled={optimizations_csv}", "--optimizations-explicit"])
        try:
            proc = subprocess.run(cmd, capture_output=True, text=True, check=True, timeout=10)
            self._hardware_plan = json.loads(proc.stdout)
            self._compute_hardware_cards()
            self.hardwarePlanChanged.emit()
        except Exception as exc:  # noqa: BLE001
            self._validation_error = f"Hardware resolution error: {exc}"
            self.validationErrorChanged.emit()

    @Slot()
    def refreshNetworkDevices(self) -> None:
        self._wired_adapters, self._has_wifi_adapter, self._active_network_mode, nm_sum, nm_det = (
            _probe_nmcli_devices()
        )
        if nm_sum != "Offline":
            self._network_summary, self._network_detail = nm_sum, nm_det
            self._network_online = True
        else:
            self._network_online = False
            self._network_summary, self._network_detail = _probe_network_text(False)
        self.wiredAdaptersChanged.emit()
        self.preflightChanged.emit()

    @Slot()
    def scanWifi(self) -> None:
        self.refreshNetworkDevices()
        if not shutil.which("nmcli"):
            # Realistic preview scan fixtures on Windows / offscreen visual test mode
            self._wifi_networks = [
                {"ssid": "NukaLab-5G", "signal": 96, "security": "WPA3", "secured": True, "in_use": True},
                {"ssid": "Studio-Workstation", "signal": 84, "security": "WPA2", "secured": True, "in_use": False},
                {"ssid": "Guest-Fast", "signal": 61, "security": "WPA2", "secured": True, "in_use": False},
                {"ssid": "Cafe-Open", "signal": 42, "security": "Open", "secured": False, "in_use": False},
            ]
            self._wifi_status = "Found 4 nearby Wi-Fi networks (preview)"
            self.wifiNetworksChanged.emit()
            self.wifiStatusChanged.emit()
            return

        if not self._has_wifi_adapter:
            self._wifi_networks = []
            self._wifi_status = "No Wi-Fi adapter detected — use Wired Ethernet"
            self.wifiNetworksChanged.emit()
            self.wifiStatusChanged.emit()
            return

        if self._wifi_scanning:
            return

        self._wifi_scanning = True
        self._wifi_status = "Scanning nearby Wi-Fi networks..."
        self.networkActivityChanged.emit()
        self.wifiStatusChanged.emit()

        proc = QProcess(self)
        proc.setProcessChannelMode(QProcess.ProcessChannelMode.SeparateChannels)
        proc.finished.connect(self._on_wifi_scan_finished)
        self._wifi_scan_proc = proc
        proc.start(
            "nmcli",
            ["-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY", "dev", "wifi", "list", "--rescan", "yes"],
        )

    def _on_wifi_scan_finished(self, _exit_code: int, _exit_status: QProcess.ExitStatus) -> None:
        proc = self._wifi_scan_proc
        self._wifi_scan_proc = None
        self._wifi_scanning = False

        if proc is not None:
            stdout = bytes(proc.readAllStandardOutput()).decode("utf-8", errors="replace")
            stderr = bytes(proc.readAllStandardError()).decode("utf-8", errors="replace").strip()
            best_by_ssid: dict[str, dict] = {}
            for raw in stdout.splitlines():
                parts = _split_nmcli_terse(raw)
                if len(parts) < 4:
                    continue
                in_use = parts[0].strip() == "*"
                ssid = parts[1].strip()
                if not ssid:
                    continue
                try:
                    signal = int(parts[2].strip() or "0")
                except ValueError:
                    signal = 0
                raw_sec = parts[3].strip()
                if not raw_sec or raw_sec == "--":
                    sec = "Open"
                    secured = False
                elif "WPA3" in raw_sec or "SAE" in raw_sec:
                    sec = "WPA3"
                    secured = True
                elif "WPA2" in raw_sec:
                    sec = "WPA2"
                    secured = True
                else:
                    sec = raw_sec.split()[0]
                    secured = True

                prev = best_by_ssid.get(ssid)
                if prev is None or (in_use and not prev["in_use"]) or (
                    in_use == prev["in_use"] and signal > prev["signal"]
                ):
                    best_by_ssid[ssid] = {
                        "ssid": ssid,
                        "signal": signal,
                        "security": sec,
                        "secured": secured,
                        "in_use": in_use,
                    }

            ordered = sorted(
                best_by_ssid.values(),
                key=lambda item: (not item["in_use"], -int(item["signal"]), item["ssid"].lower()),
            )
            self._wifi_networks = ordered[:20]
            if self._wifi_networks:
                self._wifi_status = f"Found {len(self._wifi_networks)} Wi-Fi network(s)"
            elif stderr:
                self._wifi_status = stderr
            else:
                self._wifi_status = "No Wi-Fi networks found — click Scan Wi-Fi to retry"
            proc.deleteLater()

        self.wifiNetworksChanged.emit()
        self.wifiStatusChanged.emit()
        self.networkActivityChanged.emit()

    def _run_nmcli_action(self, args: list[str], label: str) -> None:
        if not shutil.which("nmcli"):
            self._wifi_status = f"{label} (preview mode)"
            self.wifiStatusChanged.emit()
            return
        if self._network_busy:
            return
        self._network_busy = True
        self._net_action_label = label
        self._wifi_status = f"{label}..."
        self.networkActivityChanged.emit()
        self.wifiStatusChanged.emit()

        proc = QProcess(self)
        proc.setProcessChannelMode(QProcess.ProcessChannelMode.SeparateChannels)
        proc.finished.connect(self._on_net_action_finished)
        self._net_action_proc = proc
        proc.start("nmcli", args)

    def _on_net_action_finished(self, exit_code: int, _exit_status: QProcess.ExitStatus) -> None:
        proc = self._net_action_proc
        self._net_action_proc = None
        self._network_busy = False

        if proc is not None:
            stdout = bytes(proc.readAllStandardOutput()).decode("utf-8", errors="replace").strip()
            stderr = bytes(proc.readAllStandardError()).decode("utf-8", errors="replace").strip()
            if exit_code == 0:
                self._wifi_status = f"{self._net_action_label} succeeded"
                self.refreshPreflight()
                if self._has_wifi_adapter:
                    self.scanWifi()
            else:
                self._wifi_status = stderr or stdout or f"{self._net_action_label} failed"
            proc.deleteLater()

        self.wifiStatusChanged.emit()
        self.networkActivityChanged.emit()

    @Slot(str, str, bool)
    def connectWifi(self, ssid: str, password: str, hidden: bool = False) -> None:
        cleaned = ssid.strip()
        if not cleaned:
            return
        args = ["dev", "wifi", "connect", cleaned]
        if password:
            args.extend(["password", password])
        if hidden:
            args.extend(["hidden", "yes"])
        self._run_nmcli_action(args, f"Connecting to {cleaned}")

    @Slot()
    def disconnectWifi(self) -> None:
        if not shutil.which("nmcli"):
            self._wifi_status = "Disconnected Wi-Fi (preview mode)"
            self.wifiStatusChanged.emit()
            return
        try:
            proc = subprocess.run(
                ["nmcli", "-t", "-f", "DEVICE,TYPE,STATE", "dev"],
                capture_output=True,
                text=True,
                timeout=4,
                check=False,
            )
            for raw in proc.stdout.splitlines():
                parts = _split_nmcli_terse(raw)
                if len(parts) >= 3 and parts[1] == "wifi" and parts[2] == "connected":
                    self._run_nmcli_action(["dev", "disconnect", parts[0]], f"Disconnecting {parts[0]}")
                    return
        except Exception:  # noqa: BLE001
            pass

    @Slot(str)
    def connectWired(self, device: str) -> None:
        dev = device.strip()
        if not dev:
            return
        self._run_nmcli_action(["dev", "connect", dev], f"Connecting wired {dev}")

    @Slot(str)
    def disconnectWired(self, device: str) -> None:
        dev = device.strip()
        if not dev:
            return
        self._run_nmcli_action(["dev", "disconnect", dev], f"Disconnecting wired {dev}")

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
        payload_bytes = json.dumps(plan).encode("utf-8")
        if os.name != "nt":
            fd = os.open(str(plan_file), os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
            with os.fdopen(fd, "wb") as fh:
                fh.write(payload_bytes)
        else:
            plan_file.write_bytes(payload_bytes)

        val_cmd = [*self._backend, *self._quirks_args, "api", "validate-plan", "--plan-file", str(plan_file)]
        try:
            val_proc = subprocess.run(val_cmd, capture_output=True, text=True, check=False, timeout=15)
        except (OSError, subprocess.SubprocessError) as exc:
            self._validation_error = f"Installer backend failed to validate plan: {exc}"
            self._cleanup_plan_file(plan_file)
            self.validationErrorChanged.emit()
            return False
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
        self._result_seen = False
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
        proc.errorOccurred.connect(self._on_proc_error)
        proc.finished.connect(self._on_proc_finished)
        self._proc = proc

        prog = self._backend[0]
        args = [*self._backend[1:], *self._quirks_args, "api", "execute", "--plan-file", str(plan_file)]
        proc.start(prog, args)
        return True

    def _on_proc_error(self, error: QProcess.ProcessError) -> None:
        if error == QProcess.ProcessError.FailedToStart and self._installing:
            self._installing = False
            self._install_done = True
            self._install_ok = False
            self._current_stage_title = "Failed: Could not launch nuka-installer backend"
            self._append_log("[error] Failed to start nuka-installer backend process")
            self._cleanup_plan_file(self._plan_tmp_path)
            self._plan_tmp_path = None
            if self._proc is not None:
                self._proc.deleteLater()
                self._proc = None
            self.installingChanged.emit()
            self.installProgressChanged.emit()
            self.installFinished.emit(False, self._current_stage_title)

    @staticmethod
    def _partition_path(disk: str, part_num: int) -> str:
        clean = disk.rstrip("/")
        sep = "p" if clean and clean[-1].isdigit() else ""
        return f"{clean}{sep}{part_num}"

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

        mode_key = str(form.get("partitionMode", "wipe-and-install"))
        if mode_key == "reuse-efi-and-free-space":
            efi_p = str(form.get("customEfiPartition", "")).strip()
            partition_mode: dict = {
                "mode": "reuse-efi-and-free-space",
                "efi_partition": efi_p or None,
            }
        elif mode_key == "custom-partitions":
            efi_p = str(form.get("customEfiPartition", "")).strip() or self._partition_path(target_disk, 1)
            root_p = str(form.get("customRootPartition", "")).strip() or self._partition_path(target_disk, 2)
            home_p = str(form.get("customHomePartition", "")).strip() or None
            partition_mode = {
                "mode": "custom-partitions",
                "efi_partition": efi_p,
                "root_partition": root_p,
                "home_partition": home_p,
                "format_efi": bool(form.get("formatCustomEfi", False)),
            }
        else:
            partition_mode = {"mode": "wipe-and-install"}

        extra_mounts_raw = list(form.get("extraMounts") or [])
        extra_mounts: list[dict] = []
        for item in extra_mounts_raw:
            dev = str(item.get("device", "")).strip()
            mp = str(item.get("mountpoint", "")).strip()
            fstype = str(item.get("fstype", "auto")).strip() or "auto"
            opts = str(item.get("options", "")).strip()
            if dev and mp:
                extra_mounts.append({
                    "device": dev,
                    "mountpoint": mp,
                    "fstype": fstype,
                    "options": opts,
                })

        kernel_sel = str(form.get("kernelSelection", "all-recommended")).strip() or "all-recommended"

        return {
            "target_disk": target_disk,
            "target_disk_size_bytes": disk_size,
            "partition_mode": partition_mode,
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
            "extra_mounts": extra_mounts,
            "kernel_selection": kernel_sel,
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
            reported_pct = int(obj.get("percent", self._install_percent))
            if self._current_stage_index == 5 and self._is_linux_live and not self._dry_run:
                self._install_percent = max(self._install_percent, min(reported_pct, 48))
                if not self._stage5_timer.isActive():
                    self._stage5_timer.start()
            else:
                if self._stage5_timer.isActive():
                    self._stage5_timer.stop()
                self._install_percent = max(self._install_percent, reported_pct)
            msg = str(obj.get("message", ""))
            self._append_log(msg)
        elif kind == "result":
            if self._stage5_timer.isActive():
                self._stage5_timer.stop()
            self._result_seen = True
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
        if len(self._install_log_lines) > 400:
            self._install_log_lines = self._install_log_lines[-400:]
        self.installLogAppended.emit(line)
        self.installProgressChanged.emit()

    def _poll_stage5_progress(self) -> None:
        if not self._installing or self._current_stage_index != 5 or self._dry_run:
            self._stage5_timer.stop()
            return
        try:
            pkg_dir = Path("/mnt/var/cache/pacman/pkg")
            dl_bytes = 0
            if pkg_dir.is_dir():
                with os.scandir(pkg_dir) as it:
                    for entry in it:
                        try:
                            dl_bytes += entry.stat().st_size
                        except OSError:
                            pass
            installed_count = 0
            pac_log = Path("/mnt/var/log/pacman.log")
            if pac_log.is_file():
                installed_count = pac_log.read_text(encoding="utf-8", errors="ignore").count("[ALPM] installed ")
            # Smoothly progress Stage 5 across 46% -> 64% during download and 64% -> 76% during unpack
            dl_mb = dl_bytes / (1024 * 1024)
            dl_frac = min(1.0, dl_mb / 800.0)
            inst_frac = min(1.0, installed_count / 220.0)
            target_pct = 46 + int(dl_frac * 18) + int(inst_frac * 12)
            if target_pct > self._install_percent and target_pct <= 76:
                self._install_percent = target_pct
                self.installProgressChanged.emit()
        except OSError:
            pass

    def _on_proc_finished(self, exit_code: int, _exit_status: QProcess.ExitStatus) -> None:
        if self._stage5_timer.isActive():
            self._stage5_timer.stop()
        self._on_stdout_ready()
        if self._stdout_buf.strip():
            self._handle_ndjson_line(self._stdout_buf.strip())
            self._stdout_buf = ""
        self._on_stderr_ready()
        if self._proc is not None:
            self._proc.deleteLater()
            self._proc = None
        if self._plan_tmp_path is not None:
            self._cleanup_plan_file(self._plan_tmp_path)
            self._plan_tmp_path = None
        self._installing = False
        self._install_done = True
        if not self._result_seen:
            if exit_code == 0:
                self._install_ok = True
            else:
                self._install_ok = False
                self._current_stage_title = f"Failed: installer exited with code {exit_code}"
                self.installProgressChanged.emit()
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
