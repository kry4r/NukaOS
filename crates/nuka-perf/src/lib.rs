//! NukaOS Pure-Rust Performance Monitor Telemetry Engine (`nuka-perf`).
//!
//! Zero-bloat `/proc` + `/sys` + DRM/GPU sampler emitting structured JSON snapshots
//! and rolling sparkline histories for the `nuka-perf` frosted HUD plugin.

use std::collections::VecDeque;
use std::time::{Instant, SystemTime, UNIX_EPOCH};

use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct ProcessMetric {
    pub pid: u32,
    pub name: String,
    pub cpu_percent: f32,
    pub rss_mib: f32,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct PerfSnapshot {
    pub timestamp_unix: u64,
    pub cpu_percent: f32,
    pub cpu_freq_ghz: f32,
    pub cpu_temp_c: Option<f32>,
    pub cpu_cores: u32,
    pub load_1m: f32,
    pub ram_used_gib: f32,
    pub ram_total_gib: f32,
    pub ram_percent: f32,
    pub swap_used_gib: f32,
    pub swap_total_gib: f32,
    pub gpu_name: String,
    pub gpu_percent: f32,
    pub gpu_temp_c: Option<f32>,
    pub gpu_vram_used_mib: u64,
    pub gpu_vram_total_mib: u64,
    pub disk_read_mbs: f32,
    pub disk_write_mbs: f32,
    pub net_rx_mbs: f32,
    pub net_tx_mbs: f32,
    pub power_watts: Option<f32>,
    pub scheduler_mode: String,
    pub cpu_history: Vec<f32>,
    pub ram_history: Vec<f32>,
    pub gpu_history: Vec<f32>,
    pub net_history: Vec<f32>,
    pub top_processes: Vec<ProcessMetric>,
}

/// Stateful incremental sampler keeping rolling 40-point histories and delta counters.
pub struct PerfSampler {
    history_cap: usize,
    cpu_hist: VecDeque<f32>,
    ram_hist: VecDeque<f32>,
    gpu_hist: VecDeque<f32>,
    net_hist: VecDeque<f32>,
    #[cfg(target_os = "linux")]
    prev_cpu: Option<(u64, u64)>,
    #[cfg(target_os = "linux")]
    prev_net: Option<(Instant, u64, u64)>,
    #[cfg(target_os = "linux")]
    prev_disk: Option<(Instant, u64, u64)>,
    #[cfg(not(target_os = "linux"))]
    _started: Instant,
}

impl Default for PerfSampler {
    fn default() -> Self {
        Self::new(40)
    }
}

impl PerfSampler {
    #[must_use]
    pub fn new(history_cap: usize) -> Self {
        Self {
            history_cap: history_cap.clamp(8, 120),
            cpu_hist: VecDeque::new(),
            ram_hist: VecDeque::new(),
            gpu_hist: VecDeque::new(),
            net_hist: VecDeque::new(),
            #[cfg(target_os = "linux")]
            prev_cpu: None,
            #[cfg(target_os = "linux")]
            prev_net: None,
            #[cfg(target_os = "linux")]
            prev_disk: None,
            #[cfg(not(target_os = "linux"))]
            _started: Instant::now(),
        }
    }

    fn push_ring(ring: &mut VecDeque<f32>, val: f32, cap: usize) {
        ring.push_back(val);
        while ring.len() > cap {
            ring.pop_front();
        }
    }

    #[must_use]
    pub fn sample(&mut self) -> PerfSnapshot {
        #[cfg(target_os = "linux")]
        {
            self.sample_linux()
        }
        #[cfg(not(target_os = "linux"))]
        {
            self.sample_portable()
        }
    }

    #[cfg(not(target_os = "linux"))]
    fn sample_portable(&mut self) -> PerfSnapshot {
        let cores = u32::try_from(
            std::thread::available_parallelism().map_or(1, std::num::NonZeroUsize::get),
        )
        .unwrap_or(1);
        Self::push_ring(&mut self.cpu_hist, 0.0, self.history_cap);
        Self::push_ring(&mut self.ram_hist, 0.0, self.history_cap);
        Self::push_ring(&mut self.gpu_hist, 0.0, self.history_cap);
        Self::push_ring(&mut self.net_hist, 0.0, self.history_cap);
        PerfSnapshot {
            timestamp_unix: now_unix(),
            cpu_percent: 0.0,
            cpu_freq_ghz: 0.0,
            cpu_temp_c: None,
            cpu_cores: cores,
            load_1m: 0.0,
            ram_used_gib: 0.0,
            ram_total_gib: 0.0,
            ram_percent: 0.0,
            swap_used_gib: 0.0,
            swap_total_gib: 0.0,
            gpu_name: "Generic".to_owned(),
            gpu_percent: 0.0,
            gpu_temp_c: None,
            gpu_vram_used_mib: 0,
            gpu_vram_total_mib: 0,
            disk_read_mbs: 0.0,
            disk_write_mbs: 0.0,
            net_rx_mbs: 0.0,
            net_tx_mbs: 0.0,
            power_watts: None,
            scheduler_mode: "Auto".to_owned(),
            cpu_history: self.cpu_hist.iter().copied().collect(),
            ram_history: self.ram_hist.iter().copied().collect(),
            gpu_history: self.gpu_hist.iter().copied().collect(),
            net_history: self.net_hist.iter().copied().collect(),
            top_processes: Vec::new(),
        }
    }

    #[cfg(target_os = "linux")]
    fn sample_linux(&mut self) -> PerfSnapshot {
        let now = Instant::now();
        let cpu_percent = self.sample_linux_cpu();
        let cpu_freq_ghz = read_cpu_freq_ghz();
        let cpu_temp_c = read_cpu_temp_c();
        let cpu_cores = u32::try_from(
            std::thread::available_parallelism().map_or(1, std::num::NonZeroUsize::get),
        )
        .unwrap_or(1);
        let load_1m = read_load_1m();
        let (ram_used_gib, ram_total_gib, ram_percent, swap_used_gib, swap_total_gib) =
            read_linux_memory();
        let (gpu_name, gpu_percent, gpu_temp_c, gpu_vram_used_mib, gpu_vram_total_mib) =
            read_linux_gpu();
        let (disk_read_mbs, disk_write_mbs) = self.sample_linux_disk(now);
        let (net_rx_mbs, net_tx_mbs) = self.sample_linux_net(now);
        let power_watts = read_battery_watts();
        let scheduler_mode = read_scheduler_mode();
        let top_processes = read_top_processes(5);

        Self::push_ring(&mut self.cpu_hist, cpu_percent, self.history_cap);
        Self::push_ring(&mut self.ram_hist, ram_percent, self.history_cap);
        Self::push_ring(&mut self.gpu_hist, gpu_percent, self.history_cap);
        Self::push_ring(
            &mut self.net_hist,
            (net_rx_mbs + net_tx_mbs).min(1000.0),
            self.history_cap,
        );

        PerfSnapshot {
            timestamp_unix: now_unix(),
            cpu_percent,
            cpu_freq_ghz,
            cpu_temp_c,
            cpu_cores,
            load_1m,
            ram_used_gib,
            ram_total_gib,
            ram_percent,
            swap_used_gib,
            swap_total_gib,
            gpu_name,
            gpu_percent,
            gpu_temp_c,
            gpu_vram_used_mib,
            gpu_vram_total_mib,
            disk_read_mbs,
            disk_write_mbs,
            net_rx_mbs,
            net_tx_mbs,
            power_watts,
            scheduler_mode,
            cpu_history: self.cpu_hist.iter().copied().collect(),
            ram_history: self.ram_hist.iter().copied().collect(),
            gpu_history: self.gpu_hist.iter().copied().collect(),
            net_history: self.net_hist.iter().copied().collect(),
            top_processes,
        }
    }

    #[cfg(target_os = "linux")]
    fn sample_linux_cpu(&mut self) -> f32 {
        let Ok(raw) = std::fs::read_to_string("/proc/stat") else {
            return 0.0;
        };
        let Some(first) = raw.lines().next() else {
            return 0.0;
        };
        let nums: Vec<u64> = first
            .split_whitespace()
            .skip(1)
            .filter_map(|s| s.parse().ok())
            .collect();
        if nums.len() < 5 {
            return 0.0;
        }
        let total: u64 = nums.iter().copied().sum();
        let idle = nums[3] + nums[4];
        let pct = if let Some((pt, pi)) = self.prev_cpu {
            let dt = total.saturating_sub(pt).max(1);
            let di = idle.saturating_sub(pi);
            ((dt.saturating_sub(di) as f64 / dt as f64) * 100.0).clamp(0.0, 100.0) as f32
        } else {
            0.0
        };
        self.prev_cpu = Some((total, idle));
        (pct * 10.0).round() / 10.0
    }

    #[cfg(target_os = "linux")]
    fn sample_linux_net(&mut self, now: Instant) -> (f32, f32) {
        let Ok(raw) = std::fs::read_to_string("/proc/net/dev") else {
            return (0.0, 0.0);
        };
        let mut rx = 0u64;
        let mut tx = 0u64;
        for line in raw.lines().skip(2) {
            if let Some((iface, data)) = line.split_once(':') {
                let name = iface.trim();
                if name == "lo" || name.starts_with("veth") || name.starts_with("docker") {
                    continue;
                }
                let cols: Vec<&str> = data.split_whitespace().collect();
                if cols.len() >= 9 {
                    rx = rx.saturating_add(cols[0].parse().unwrap_or(0));
                    tx = tx.saturating_add(cols[8].parse().unwrap_or(0));
                }
            }
        }
        let rates = if let Some((prev_t, prx, ptx)) = self.prev_net {
            let dt = now.duration_since(prev_t).as_secs_f64().max(0.05);
            let mib = 1024.0 * 1024.0;
            (
                ((rx.saturating_sub(prx) as f64 / mib) / dt) as f32,
                ((tx.saturating_sub(ptx) as f64 / mib) / dt) as f32,
            )
        } else {
            (0.0, 0.0)
        };
        self.prev_net = Some((now, rx, tx));
        (
            (rates.0 * 100.0).round() / 100.0,
            (rates.1 * 100.0).round() / 100.0,
        )
    }

    #[cfg(target_os = "linux")]
    fn sample_linux_disk(&mut self, now: Instant) -> (f32, f32) {
        let Ok(raw) = std::fs::read_to_string("/proc/diskstats") else {
            return (0.0, 0.0);
        };
        let mut read_sectors = 0u64;
        let mut write_sectors = 0u64;
        for line in raw.lines() {
            let cols: Vec<&str> = line.split_whitespace().collect();
            if cols.len() < 10 {
                continue;
            }
            let dev = cols[2];
            let is_whole = (dev.starts_with("nvme") && !dev.contains('p'))
                || (dev.starts_with("sd") && dev.len() == 3)
                || (dev.starts_with("vd") && dev.len() == 3);
            if is_whole {
                read_sectors = read_sectors.saturating_add(cols[5].parse().unwrap_or(0));
                write_sectors = write_sectors.saturating_add(cols[9].parse().unwrap_or(0));
            }
        }
        let rates = if let Some((prev_t, pr, pw)) = self.prev_disk {
            let dt = now.duration_since(prev_t).as_secs_f64().max(0.05);
            let mib_per_sector = 512.0 / (1024.0 * 1024.0);
            (
                ((read_sectors.saturating_sub(pr) as f64 * mib_per_sector) / dt) as f32,
                ((write_sectors.saturating_sub(pw) as f64 * mib_per_sector) / dt) as f32,
            )
        } else {
            (0.0, 0.0)
        };
        self.prev_disk = Some((now, read_sectors, write_sectors));
        (
            (rates.0 * 10.0).round() / 10.0,
            (rates.1 * 10.0).round() / 10.0,
        )
    }
}

#[cfg(target_os = "linux")]
fn read_cpu_freq_ghz() -> f32 {
    if let Ok(raw) =
        std::fs::read_to_string("/sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq")
        && let Ok(khz) = raw.trim().parse::<f32>()
    {
        return ((khz / 1_000_000.0) * 100.0).round() / 100.0;
    }
    0.0
}

#[cfg(target_os = "linux")]
fn read_cpu_temp_c() -> Option<f32> {
    for idx in 0..10 {
        let p = format!("/sys/class/thermal/thermal_zone{idx}/temp");
        if let Ok(raw) = std::fs::read_to_string(&p)
            && let Ok(mc) = raw.trim().parse::<f32>()
            && mc > 1000.0
            && mc < 130_000.0
        {
            return Some((mc / 100.0).round() / 10.0);
        }
    }
    None
}

#[cfg(target_os = "linux")]
fn read_load_1m() -> f32 {
    std::fs::read_to_string("/proc/loadavg")
        .ok()
        .and_then(|s| s.split_whitespace().next()?.parse().ok())
        .unwrap_or(0.0)
}

#[cfg(target_os = "linux")]
fn read_linux_memory() -> (f32, f32, f32, f32, f32) {
    let Ok(raw) = std::fs::read_to_string("/proc/meminfo") else {
        return (0.0, 0.0, 0.0, 0.0, 0.0);
    };
    let mut mem_total = 0u64;
    let mut mem_avail = 0u64;
    let mut swap_total = 0u64;
    let mut swap_free = 0u64;
    for line in raw.lines() {
        let val = |s: &str| {
            s.split_whitespace()
                .next()
                .and_then(|x| x.parse().ok())
                .unwrap_or(0)
        };
        if let Some(r) = line.strip_prefix("MemTotal:") {
            mem_total = val(r);
        } else if let Some(r) = line.strip_prefix("MemAvailable:") {
            mem_avail = val(r);
        } else if let Some(r) = line.strip_prefix("SwapTotal:") {
            swap_total = val(r);
        } else if let Some(r) = line.strip_prefix("SwapFree:") {
            swap_free = val(r);
        }
    }
    let gib = 1024.0 * 1024.0;
    let used = mem_total.saturating_sub(mem_avail);
    let swap_used = swap_total.saturating_sub(swap_free);
    let pct = if mem_total > 0 {
        ((used as f64 / mem_total as f64) * 100.0) as f32
    } else {
        0.0
    };
    (
        ((used as f64 / gib) * 10.0).round() as f32 / 10.0,
        ((mem_total as f64 / gib) * 10.0).round() as f32 / 10.0,
        (pct * 10.0).round() / 10.0,
        ((swap_used as f64 / gib) * 10.0).round() as f32 / 10.0,
        ((swap_total as f64 / gib) * 10.0).round() as f32 / 10.0,
    )
}

#[cfg(target_os = "linux")]
fn read_linux_gpu() -> (String, f32, Option<f32>, u64, u64) {
    // 1. AMD sysfs (`amdgpu`)
    for card in 0..4 {
        let base = format!("/sys/class/drm/card{card}/device");
        let busy_path = format!("{base}/gpu_busy_percent");
        if let Ok(busy_raw) = std::fs::read_to_string(&busy_path) {
            let busy: f32 = busy_raw.trim().parse().unwrap_or(0.0);
            let vram_used = std::fs::read_to_string(format!("{base}/mem_info_vram_used"))
                .ok()
                .and_then(|s| s.trim().parse::<u64>().ok())
                .unwrap_or(0)
                / (1024 * 1024);
            let vram_total = std::fs::read_to_string(format!("{base}/mem_info_vram_total"))
                .ok()
                .and_then(|s| s.trim().parse::<u64>().ok())
                .unwrap_or(0)
                / (1024 * 1024);
            return ("AMD GPU".to_owned(), busy, None, vram_used, vram_total);
        }
    }
    // 2. NVIDIA (`nvidia-smi`)
    if let Ok(out) = std::process::Command::new("nvidia-smi")
        .args([
            "--query-gpu=name,utilization.gpu,temperature.gpu,memory.used,memory.total",
            "--format=csv,noheader,nounits",
        ])
        .output()
        && out.status.success()
    {
        let txt = String::from_utf8_lossy(&out.stdout);
        if let Some(first) = txt.lines().next() {
            let cols: Vec<&str> = first.split(',').map(str::trim).collect();
            if cols.len() >= 5 {
                return (
                    cols[0].to_owned(),
                    cols[1].parse().unwrap_or(0.0),
                    cols[2].parse().ok(),
                    cols[3].parse().unwrap_or(0),
                    cols[4].parse().unwrap_or(0),
                );
            }
        }
    }
    ("Integrated GPU".to_owned(), 0.0, None, 0, 0)
}

#[cfg(target_os = "linux")]
fn read_battery_watts() -> Option<f32> {
    for bat in ["BAT0", "BAT1"] {
        let p = format!("/sys/class/power_supply/{bat}/power_now");
        if let Ok(raw) = std::fs::read_to_string(&p)
            && let Ok(uw) = raw.trim().parse::<f32>()
            && uw > 0.0
        {
            return Some((uw / 100_000.0).round() / 10.0);
        }
    }
    None
}

#[cfg(target_os = "linux")]
fn read_scheduler_mode() -> String {
    let p = nuka_core::NukaPaths::standard()
        .user_runtime_dir
        .join("schedd-state.json");
    if let Ok(raw) = std::fs::read_to_string(p)
        && let Ok(v) = serde_json::from_str::<serde_json::Value>(&raw)
    {
        let prof = v
            .get("profile")
            .or_else(|| v.get("mode"))
            .and_then(serde_json::Value::as_str)
            .unwrap_or("Auto");
        let scx = v
            .get("sched_ext")
            .and_then(serde_json::Value::as_str)
            .unwrap_or("EEVDF");
        return format!("{prof} · {scx}");
    }
    "Auto · EEVDF".to_owned()
}

#[cfg(target_os = "linux")]
fn read_top_processes(limit: usize) -> Vec<ProcessMetric> {
    let Ok(entries) = std::fs::read_dir("/proc") else {
        return Vec::new();
    };
    let mut list = Vec::new();
    for entry in entries.filter_map(Result::ok) {
        let fname = entry.file_name();
        let Ok(pid) = fname.to_string_lossy().parse::<u32>() else {
            continue;
        };
        let Ok(status) = std::fs::read_to_string(entry.path().join("status")) else {
            continue;
        };
        let mut name = String::new();
        let mut rss_kib = 0u64;
        for line in status.lines() {
            if let Some(v) = line.strip_prefix("Name:") {
                name = v.trim().to_owned();
            } else if let Some(v) = line.strip_prefix("VmRSS:") {
                rss_kib = v
                    .split_whitespace()
                    .next()
                    .and_then(|s| s.parse().ok())
                    .unwrap_or(0);
            }
        }
        if !name.is_empty() && rss_kib > 0 {
            list.push(ProcessMetric {
                pid,
                name,
                cpu_percent: 0.0,
                rss_mib: ((rss_kib as f64 / 1024.0) * 10.0).round() as f32 / 10.0,
            });
        }
    }
    list.sort_by(|a, b| b.rss_mib.total_cmp(&a.rss_mib));
    list.truncate(limit);
    list
}

#[must_use]
pub fn now_unix() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_or(0, |d| d.as_secs())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn sampler_maintains_bounded_sparkline_ring() {
        let mut sampler = PerfSampler::new(8);
        for _ in 0..12 {
            let snap = sampler.sample();
            assert!(snap.cpu_history.len() <= 8);
            assert!(snap.cpu_cores >= 1);
        }
        let final_snap = sampler.sample();
        assert_eq!(final_snap.cpu_history.len(), 8);
    }
}
