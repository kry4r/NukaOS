#!/usr/bin/env python3
"""NukaOS Lightweight Server Telemetry Probe Agent (ServerStatus-inspired).

Zero external dependencies (Python 3.8+ standard library only).
Designed for minimal footprint (<12 MiB RSS) on any Linux VPS/homelab node,
paired seamlessly with Cloudflare Tunnel (`127.0.0.1` loopback-only exposure)
or ServerStatus-style HTTP push ingest.

Metrics collected:
  - CPU %, core count, Load 1m / 5m / 15m, thermal sensor
  - RAM used/total/%, Swap used/total, Root disk used/total/%
  - Live RX/TX KiB/s + cumulative GiB traffic counters
  - IPv4 / IPv6 connectivity (`online4` / `online6`)
  - TCP/UDP socket counts, established TCP, process & thread counts
  - Virtualization type (`kvm`, `lxc`, `docker`, `baremetal`), OS, uptime, region
  - Concurrent multi-target TCP ping latency + rolling packet-loss probes
"""

from __future__ import annotations

import argparse
from collections import deque
import http.server
import json
import os
import platform
import shutil
import socket
import subprocess
import sys
import threading
import time
import urllib.error
import urllib.request
from typing import Any


DEFAULT_PING_TARGETS = "CF:1.1.1.1:443,GG:8.8.8.8:443,CN:223.5.5.5:443"
SKIP_IFACE_PREFIXES = ("lo", "docker", "veth", "br-", "virbr", "cni", "flannel", "cali", "tun", "wg")


def _detect_os_pretty() -> str:
    try:
        with open("/etc/os-release", encoding="utf-8") as f:
            for line in f:
                if line.startswith("PRETTY_NAME="):
                    return line.split("=", 1)[1].strip().strip('"')
    except OSError:
        pass
    return platform.platform(terse=True)


def _detect_virt() -> str:
    try:
        out = subprocess.run(
            ["systemd-detect-virt"],
            capture_output=True,
            text=True,
            timeout=1.0,
            check=False,
        )
        val = out.stdout.strip().lower()
        if val and val != "none":
            return val
    except (OSError, subprocess.SubprocessError):
        pass
    if os.path.exists("/.dockerenv"):
        return "docker"
    try:
        with open("/sys/class/dmi/id/product_name", encoding="utf-8") as f:
            prod = f.read().strip().lower()
            for tag in ("kvm", "qemu", "vmware", "virtualbox", "xen", "hyper-v"):
                if tag in prod:
                    return tag
    except OSError:
        pass
    return "baremetal"


def _parse_ping_targets(raw: str) -> list[tuple[str, str, int]]:
    targets: list[tuple[str, str, int]] = []
    for chunk in raw.split(","):
        chunk = chunk.strip()
        if not chunk:
            continue
        parts = chunk.split(":")
        if len(parts) == 3:
            name, host, port_s = parts
            try:
                targets.append((name.strip(), host.strip(), int(port_s)))
            except ValueError:
                continue
        elif len(parts) == 2:
            name, host = parts
            targets.append((name.strip(), host.strip(), 443))
    return targets


class ProbeCollector:
    """Thread-safe Linux /proc & /sys collector with background ping & IPv4/v6 checks."""

    def __init__(
        self,
        server_name: str,
        region: str,
        ping_targets: list[tuple[str, str, int]],
        ping_interval: float = 10.0,
    ) -> None:
        self._lock = threading.Lock()
        self._server_name = server_name
        self._region = region
        self._os_pretty = _detect_os_pretty()
        self._virt = _detect_virt()
        self._ping_targets = ping_targets
        self._ping_interval = max(3.0, ping_interval)

        self._prev_cpu: tuple[int, int] | None = None
        self._prev_net: tuple[float, int, int] | None = None

        self._online4 = True
        self._online6 = False
        self._ping_windows: dict[str, deque[float | None]] = {
            name: deque(maxlen=30) for name, _, _ in ping_targets
        }
        self._ping_snapshot: list[dict[str, Any]] = [
            {"name": name, "target": host, "latency_ms": 0.0, "loss_percent": 0.0}
            for name, host, _ in ping_targets
        ]

        # Prime delta counters
        self._read_cpu_percent()
        self._read_net()

    def start_background_probes(self) -> None:
        t = threading.Thread(target=self._ping_loop, name="nuka-probe-ping", daemon=True)
        t.start()

    def _tcp_probe(self, host: str, port: int, family: int = socket.AF_UNSPEC, timeout: float = 1.6) -> float | None:
        t0 = time.monotonic()
        try:
            infos = socket.getaddrinfo(host, port, family, socket.SOCK_STREAM)
            if not infos:
                return None
            af, socktype, proto, _, sa = infos[0]
            with socket.socket(af, socktype, proto) as sock:
                sock.settimeout(timeout)
                sock.connect(sa)
            return round((time.monotonic() - t0) * 1000.0, 1)
        except OSError:
            return None

    def _ping_loop(self) -> None:
        while True:
            v4_ok = self._tcp_probe("1.1.1.1", 443, socket.AF_INET, 1.5) is not None
            v6_ok = self._tcp_probe("2606:4700:4700::1111", 443, socket.AF_INET6, 1.5) is not None

            results: list[dict[str, Any]] = []
            for name, host, port in self._ping_targets:
                ms = self._tcp_probe(host, port, socket.AF_UNSPEC, 1.8)
                win = self._ping_windows[name]
                win.append(ms)
                valid = [x for x in win if x is not None]
                loss = round(100.0 * (len(win) - len(valid)) / max(1, len(win)), 1)
                cur_ms = ms if ms is not None else (round(sum(valid) / len(valid), 1) if valid else 0.0)
                results.append(
                    {
                        "name": name,
                        "target": host,
                        "latency_ms": cur_ms,
                        "loss_percent": loss,
                    }
                )

            with self._lock:
                self._online4 = v4_ok
                self._online6 = v6_ok
                self._ping_snapshot = results

            time.sleep(self._ping_interval)

    def _read_cpu_percent(self) -> float:
        try:
            with open("/proc/stat", encoding="utf-8") as f:
                parts = [int(x) for x in f.readline().split()[1:9]]
            idle = parts[3] + parts[4]
            total = sum(parts)
            pct = 0.0
            if self._prev_cpu is not None:
                dt = max(1, total - self._prev_cpu[0])
                di = max(0, idle - self._prev_cpu[1])
                pct = max(0.0, min(100.0, 100.0 * (1.0 - di / dt)))
            self._prev_cpu = (total, idle)
            return round(pct, 1)
        except OSError:
            return 0.0

    def _read_mem_and_swap(self) -> tuple[int, int, float, int, int]:
        info: dict[str, int] = {}
        try:
            with open("/proc/meminfo", encoding="utf-8") as f:
                for line in f:
                    if ":" not in line:
                        continue
                    k, v = line.split(":", 1)
                    cols = v.strip().split()
                    if cols:
                        info[k] = int(cols[0])
        except (OSError, ValueError):
            return (0, 0, 0.0, 0, 0)

        tot = info.get("MemTotal", 0)
        avail = info.get("MemAvailable", info.get("MemFree", 0))
        used = max(0, tot - avail)
        pct = round(100.0 * used / max(1, tot), 1) if tot > 0 else 0.0

        swap_tot = info.get("SwapTotal", 0)
        swap_free = info.get("SwapFree", 0)
        swap_used = max(0, swap_tot - swap_free)
        return (used // 1024, tot // 1024, pct, swap_used // 1024, swap_tot // 1024)

    def _read_net(self) -> tuple[float, float, float, float]:
        rx_total = 0
        tx_total = 0
        try:
            with open("/proc/net/dev", encoding="utf-8") as f:
                for line in f.readlines()[2:]:
                    if ":" not in line:
                        continue
                    iface, data = line.split(":", 1)
                    iface = iface.strip()
                    if iface.startswith(SKIP_IFACE_PREFIXES):
                        continue
                    cols = data.split()
                    if len(cols) >= 9:
                        rx_total += int(cols[0])
                        tx_total += int(cols[8])
        except (OSError, ValueError):
            pass

        now = time.monotonic()
        rx_kib_s = 0.0
        tx_kib_s = 0.0
        if self._prev_net is not None:
            dt = max(0.05, now - self._prev_net[0])
            rx_kib_s = max(0.0, (rx_total - self._prev_net[1]) / 1024.0 / dt)
            tx_kib_s = max(0.0, (tx_total - self._prev_net[2]) / 1024.0 / dt)
        self._prev_net = (now, rx_total, tx_total)
        gib = 1024.0 ** 3
        return (
            round(rx_kib_s, 1),
            round(tx_kib_s, 1),
            round(rx_total / gib, 2),
            round(tx_total / gib, 2),
        )

    def _read_sockets_and_procs(self) -> tuple[int, int, int, int, int]:
        tcp_all = 0
        tcp_est = 0
        udp_all = 0
        for p in ("/proc/net/tcp", "/proc/net/tcp6"):
            try:
                with open(p, encoding="utf-8") as f:
                    for line in f.readlines()[1:]:
                        cols = line.split()
                        if len(cols) >= 4:
                            tcp_all += 1
                            if cols[3] == "01":
                                tcp_est += 1
            except OSError:
                pass
        for p in ("/proc/net/udp", "/proc/net/udp6"):
            try:
                with open(p, encoding="utf-8") as f:
                    udp_all += max(0, len(f.readlines()) - 1)
            except OSError:
                pass

        proc_count = 0
        thread_count = 0
        try:
            proc_count = sum(1 for entry in os.listdir("/proc") if entry.isdigit())
        except OSError:
            pass
        try:
            with open("/proc/loadavg", encoding="utf-8") as f:
                cols = f.read().split()
                if len(cols) >= 4 and "/" in cols[3]:
                    thread_count = int(cols[3].split("/", 1)[1])
        except (OSError, ValueError):
            pass

        return (tcp_all, tcp_est, udp_all, proc_count, thread_count)

    def _read_temp_c(self) -> float | None:
        for idx in range(8):
            p = f"/sys/class/thermal/thermal_zone{idx}/temp"
            try:
                with open(p, encoding="utf-8") as f:
                    mc = float(f.read().strip())
                if 1000.0 < mc < 130000.0:
                    return round(mc / 1000.0, 1)
            except (OSError, ValueError):
                continue
        return None

    def sample(self) -> dict[str, Any]:
        with self._lock:
            cpu_pct = self._read_cpu_percent()
            rx_kib_s, tx_kib_s, rx_gib, tx_gib = self._read_net()
            online4 = self._online4
            online6 = self._online6
            pings = list(self._ping_snapshot)

        mem_u, mem_t, mem_p, swap_u, swap_t = self._read_mem_and_swap()
        du = shutil.disk_usage("/")
        gib = 1024.0 ** 3

        l1 = l5 = l15 = 0.0
        try:
            with open("/proc/loadavg", encoding="utf-8") as f:
                cols = f.read().split()
                l1, l5, l15 = float(cols[0]), float(cols[1]), float(cols[2])
        except (OSError, ValueError, IndexError):
            pass

        uptime_secs = 0
        try:
            with open("/proc/uptime", encoding="utf-8") as f:
                uptime_secs = int(float(f.read().split()[0]))
        except (OSError, ValueError):
            pass

        tcp_all, tcp_est, udp_all, proc_cnt, thread_cnt = self._read_sockets_and_procs()

        return {
            "hostname": self._server_name or socket.gethostname(),
            "region": self._region,
            "virt": self._virt,
            "os_pretty": self._os_pretty,
            "uptime_secs": uptime_secs,
            "online4": online4,
            "online6": online6,
            "cpu_percent": cpu_pct,
            "cpu_cores": os.cpu_count() or 1,
            "load_1m": round(l1, 2),
            "load_5m": round(l5, 2),
            "load_15m": round(l15, 2),
            "mem_used_mib": mem_u,
            "mem_total_mib": mem_t,
            "mem_percent": mem_p,
            "swap_used_mib": swap_u,
            "swap_total_mib": swap_t,
            "disk_used_gib": round(du.used / gib, 1),
            "disk_total_gib": round(du.total / gib, 1),
            "disk_percent": round(100.0 * du.used / max(1, du.total), 1),
            "net_rx_kib_s": rx_kib_s,
            "net_tx_kib_s": tx_kib_s,
            "net_total_rx_gib": rx_gib,
            "net_total_tx_gib": tx_gib,
            "temp_c": self._read_temp_c(),
            "tcp_established": tcp_est,
            "tcp_count": tcp_all,
            "udp_count": udp_all,
            "process_count": proc_cnt,
            "thread_count": thread_cnt,
            "pings": pings,
            "timestamp_unix": int(time.time()),
        }


def _push_worker(collector: ProbeCollector, push_url: str, token: str, server_name: str, interval: float) -> None:
    headers = {"Content-Type": "application/json", "X-Nuka-Probe-Id": server_name}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    while True:
        try:
            payload = json.dumps(collector.sample()).encode("utf-8")
            req = urllib.request.Request(push_url, data=payload, headers=headers, method="POST")
            with urllib.request.urlopen(req, timeout=4.0):
                pass
        except (urllib.error.URLError, OSError):
            pass
        time.sleep(max(1.0, interval))


def _make_handler(collector: ProbeCollector, token: str) -> type[http.server.BaseHTTPRequestHandler]:
    expected = f"Bearer {token}" if token else ""

    class ProbeHandler(http.server.BaseHTTPRequestHandler):
        def log_message(self, format: str, *args: Any) -> None:  # noqa: A002
            return

        def do_GET(self) -> None:
            if self.path.startswith("/health"):
                body = b'{"ok":true}'
                self.send_response(200)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)
                return

            if expected and self.headers.get("Authorization") != expected:
                self.send_response(401)
                self.send_header("Content-Length", "0")
                self.end_headers()
                return

            body = json.dumps(collector.sample()).encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Cache-Control", "no-store")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

    return ProbeHandler


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="NukaOS ServerStatus-inspired Linux Probe Agent")
    parser.add_argument("--name", default=os.environ.get("NUKA_PROBE_NAME", socket.gethostname()))
    parser.add_argument("--region", default=os.environ.get("NUKA_PROBE_REGION", ""))
    parser.add_argument("--bind", default=os.environ.get("NUKA_PROBE_BIND", "127.0.0.1"))
    parser.add_argument("--port", type=int, default=int(os.environ.get("NUKA_PROBE_PORT", "9735")))
    parser.add_argument("--token", default=os.environ.get("NUKA_PROBE_TOKEN", ""))
    parser.add_argument("--ping-targets", default=os.environ.get("NUKA_PROBE_PINGS", DEFAULT_PING_TARGETS))
    parser.add_argument("--ping-interval", type=float, default=float(os.environ.get("NUKA_PROBE_PING_INTERVAL", "10")))
    parser.add_argument("--push", default=os.environ.get("NUKA_PROBE_PUSH_URL", ""))
    parser.add_argument("--push-interval", type=float, default=float(os.environ.get("NUKA_PROBE_PUSH_INTERVAL", "3")))
    parser.add_argument("--once", action="store_true", help="Sample once to stdout and exit")
    args = parser.parse_args(argv)

    collector = ProbeCollector(
        server_name=args.name,
        region=args.region.upper(),
        ping_targets=_parse_ping_targets(args.ping_targets),
        ping_interval=args.ping_interval,
    )

    if args.once:
        time.sleep(0.15)
        print(json.dumps(collector.sample(), indent=2))
        return 0

    collector.start_background_probes()

    if args.push:
        pt = threading.Thread(
            target=_push_worker,
            args=(collector, args.push, args.token, args.name, args.push_interval),
            name="nuka-probe-push",
            daemon=True,
        )
        pt.start()

    server = http.server.ThreadingHTTPServer((args.bind, args.port), _make_handler(collector, args.token))
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
