#!/usr/bin/env python3
"""NukaOS Obsidian-Alabaster-Gold Graphical Installer (Qt6 QML + PySide6).

Drives the tested Rust `nuka-installer api` (`nuka-install-core`) backend via
JSON / NDJSON IPC so zero partitioning or system-install logic is duplicated.
"""

from __future__ import annotations

import json
import os
import shutil
import stat
import subprocess
import sys
import tempfile
from pathlib import Path

from PySide6.QtCore import Property, QObject, QProcess, QUrl, Signal, Slot
from PySide6.QtGui import QFont, QGuiApplication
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


def _resolve_backend_cmd() -> list[str]:
    if shutil.which("nuka-installer"):
        return ["nuka-installer"]
    dev_bin = SCRIPT_DIR.parent / "target" / "debug" / (
        "nuka-installer.exe" if os.name == "nt" else "nuka-installer"
    )
    if dev_bin.exists():
        return [str(dev_bin)]
    return ["cargo", "run", "--quiet", "-p", "nuka-installer", "--"]


def _resolve_quirks_args() -> list[str]:
    for path in (
        Path("/usr/share/nuka/hardware/quirks.toml"),
        SCRIPT_DIR.parent / "hardware" / "quirks.toml",
    ):
        if path.exists():
            return ["--quirks", str(path)]
    return []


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

    def __init__(self, force_dry_run: bool = False) -> None:
        super().__init__()
        self._backend = _resolve_backend_cmd()
        self._quirks_args = _resolve_quirks_args()
        self._logo_url = _resolve_logo_url()

        self._is_uefi = True
        self._network_online = False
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

        self.refreshPreflight()

    @Property(str, constant=True)
    def logoUrl(self) -> str:
        return self._logo_url

    @Property(bool, notify=preflightChanged)
    def isUefi(self) -> bool:
        return self._is_uefi

    @Property(bool, notify=preflightChanged)
    def networkOnline(self) -> bool:
        return self._network_online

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
        self._disks = []
        for d in pf.get("disks", []):
            sz = int(d.get("size_bytes", 0))
            d_copy = dict(d)
            d_copy["size_gib"] = f"{sz / (1024**3):.1f} GiB"
            d_copy["basename"] = Path(str(d.get("path", ""))).name
            self._disks.append(d_copy)

        self._hardware = pf.get("hardware", {})
        self._hardware_plan = data.get("hardware_plan", {})
        self._quirks = data.get("quirks", {}).get("quirks", [])
        self._subvolumes = data.get("subvolumes", [])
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

        # Pre-validate via Rust backend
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
        self._current_stage_title = "Starting 10-stage deterministic installation..."
        self._install_log_lines = []
        self._stdout_buf = ""
        self.installingChanged.emit()
        self.installProgressChanged.emit()

        proc = QProcess(self)
        proc.setProcessChannelMode(QProcess.ProcessChannelMode.SeparateChannels)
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
    def exitToShell(self) -> None:
        QGuiApplication.quit()


def main() -> int:
    force_dry = "--dry-run" in sys.argv
    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")

    app = QGuiApplication(sys.argv)
    app.setApplicationName("NukaOS Installer")
    app.setOrganizationName("NukaOS")
    app.setFont(QFont("Inter", 10))

    bridge = InstallerBridge(force_dry_run=force_dry)
    engine = QQmlApplicationEngine()
    engine.rootContext().setContextProperty("installer", bridge)
    qml_path = SCRIPT_DIR / "qml" / "Main.qml"
    engine.load(QUrl.fromLocalFile(str(qml_path)))
    if not engine.rootObjects():
        print(f"Failed to load QML: {qml_path}", file=sys.stderr)
        return 1
    return app.exec()


if __name__ == "__main__":
    sys.exit(main())
