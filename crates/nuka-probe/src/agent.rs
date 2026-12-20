use std::io::{BufRead, BufReader, Read, Write};
use std::net::{TcpListener, TcpStream, ToSocketAddrs};
use std::path::Path;
use std::process::{Command, Stdio};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

use nuka_core::{NukaError, NukaResult};

use crate::model::{
    ProbeMetrics, ProbeTarget, ServerStatus, ServerTelemetryView, load_push_cache, save_push_cache,
};

/// Sample local host telemetry using pure `/proc` & `/sys` reads on Linux (portable fallback elsewhere).
#[must_use]
pub fn sample_local_host() -> ProbeMetrics {
    #[cfg(target_os = "linux")]
    {
        sample_linux_host()
    }
    #[cfg(not(target_os = "linux"))]
    {
        ProbeMetrics {
            hostname: std::env::var("COMPUTERNAME")
                .or_else(|_| std::env::var("HOSTNAME"))
                .unwrap_or_else(|_| "nuka-host".to_owned()),
            region: String::new(),
            virt: "host".to_owned(),
            os_pretty: std::env::consts::OS.to_owned(),
            uptime_secs: 0,
            online4: true,
            online6: false,
            cpu_percent: 0.0,
            cpu_cores: u32::try_from(
                std::thread::available_parallelism().map_or(1, std::num::NonZeroUsize::get),
            )
            .unwrap_or(1),
            load_1m: 0.0,
            load_5m: 0.0,
            load_15m: 0.0,
            mem_used_mib: 0,
            mem_total_mib: 0,
            mem_percent: 0.0,
            swap_used_mib: 0,
            swap_total_mib: 0,
            disk_used_gib: 0.0,
            disk_total_gib: 0.0,
            disk_percent: 0.0,
            net_rx_kib_s: 0.0,
            net_tx_kib_s: 0.0,
            net_total_rx_gib: 0.0,
            net_total_tx_gib: 0.0,
            temp_c: None,
            tcp_established: 0,
            tcp_count: 0,
            udp_count: 0,
            process_count: 0,
            thread_count: 0,
            pings: Vec::new(),
            timestamp_unix: now_unix(),
        }
    }
}

#[cfg(target_os = "linux")]
fn sample_linux_host() -> ProbeMetrics {
    use std::fs;

    let hostname = fs::read_to_string("/etc/hostname")
        .map(|s| s.trim().to_owned())
        .unwrap_or_else(|_| "linux".to_owned());
    let os_pretty = fs::read_to_string("/etc/os-release")
        .ok()
        .and_then(|raw| {
            raw.lines()
                .find_map(|l| l.strip_prefix("PRETTY_NAME="))
                .map(|v| v.trim_matches('"').to_owned())
        })
        .unwrap_or_else(|| "Linux".to_owned());

    let uptime_secs = fs::read_to_string("/proc/uptime")
        .ok()
        .and_then(|s| s.split_whitespace().next()?.parse::<f64>().ok())
        .map_or(0, |v| v.max(0.0) as u64);

    let (load_1m, load_5m, load_15m) = fs::read_to_string("/proc/loadavg")
        .ok()
        .map(|s| {
            let mut it = s.split_whitespace();
            let a = it.next().and_then(|x| x.parse().ok()).unwrap_or(0.0);
            let b = it.next().and_then(|x| x.parse().ok()).unwrap_or(0.0);
            let c = it.next().and_then(|x| x.parse().ok()).unwrap_or(0.0);
            (a, b, c)
        })
        .unwrap_or((0.0, 0.0, 0.0));

    let cpu_cores =
        u32::try_from(std::thread::available_parallelism().map_or(1, std::num::NonZeroUsize::get))
            .unwrap_or(1);

    let cpu_percent = sample_cpu_percent_delta();

    let (mem_used_mib, mem_total_mib, mem_percent, swap_used_mib, swap_total_mib) = read_meminfo();
    let (disk_used_gib, disk_total_gib, disk_percent) = Command::new("df")
        .args(["-B1", "/"])
        .output()
        .ok()
        .and_then(|out| parse_df_root(&String::from_utf8_lossy(&out.stdout)))
        .unwrap_or((0.0, 0.0, 0.0));

    let temp_c = read_thermal_temp_c();

    ProbeMetrics {
        hostname,
        region: String::new(),
        virt: "linux".to_owned(),
        os_pretty,
        uptime_secs,
        online4: true,
        online6: false,
        cpu_percent,
        cpu_cores,
        load_1m,
        load_5m,
        load_15m,
        mem_used_mib,
        mem_total_mib,
        mem_percent,
        swap_used_mib,
        swap_total_mib,
        disk_used_gib,
        disk_total_gib,
        disk_percent,
        net_rx_kib_s: 0.0,
        net_tx_kib_s: 0.0,
        net_total_rx_gib: 0.0,
        net_total_tx_gib: 0.0,
        temp_c,
        tcp_established: 0,
        tcp_count: 0,
        udp_count: 0,
        process_count: 0,
        thread_count: 0,
        pings: Vec::new(),
        timestamp_unix: now_unix(),
    }
}

#[cfg(target_os = "linux")]
fn sample_cpu_percent_delta() -> f32 {
    let Some((t1, i1)) = read_proc_stat_totals() else {
        return 0.0;
    };
    std::thread::sleep(Duration::from_millis(120));
    let Some((t2, i2)) = read_proc_stat_totals() else {
        return 0.0;
    };
    let dt = t2.saturating_sub(t1).max(1);
    let di = i2.saturating_sub(i1);
    let busy = dt.saturating_sub(di);
    ((busy as f64 / dt as f64) * 100.0).clamp(0.0, 100.0) as f32
}

#[cfg(target_os = "linux")]
fn read_proc_stat_totals() -> Option<(u64, u64)> {
    let raw = std::fs::read_to_string("/proc/stat").ok()?;
    let line = raw.lines().next()?;
    let nums: Vec<u64> = line
        .split_whitespace()
        .skip(1)
        .filter_map(|s| s.parse().ok())
        .collect();
    if nums.len() < 5 {
        return None;
    }
    let total: u64 = nums.iter().copied().sum();
    let idle = nums[3] + nums[4];
    Some((total, idle))
}

#[cfg(target_os = "linux")]
fn read_meminfo() -> (u64, u64, f32, u64, u64) {
    let Ok(raw) = std::fs::read_to_string("/proc/meminfo") else {
        return (0, 0, 0.0, 0, 0);
    };
    let mut total_kib = 0u64;
    let mut avail_kib = 0u64;
    let mut swap_total_kib = 0u64;
    let mut swap_free_kib = 0u64;
    for line in raw.lines() {
        let parse_val = |rest: &str| {
            rest.split_whitespace()
                .next()
                .and_then(|s| s.parse::<u64>().ok())
                .unwrap_or(0)
        };
        if let Some(rest) = line.strip_prefix("MemTotal:") {
            total_kib = parse_val(rest);
        } else if let Some(rest) = line.strip_prefix("MemAvailable:") {
            avail_kib = parse_val(rest);
        } else if let Some(rest) = line.strip_prefix("SwapTotal:") {
            swap_total_kib = parse_val(rest);
        } else if let Some(rest) = line.strip_prefix("SwapFree:") {
            swap_free_kib = parse_val(rest);
        }
    }
    let used_kib = total_kib.saturating_sub(avail_kib);
    let swap_used_kib = swap_total_kib.saturating_sub(swap_free_kib);
    let pct = if total_kib > 0 {
        ((used_kib as f64 / total_kib as f64) * 100.0) as f32
    } else {
        0.0
    };
    (
        used_kib / 1024,
        total_kib / 1024,
        pct,
        swap_used_kib / 1024,
        swap_total_kib / 1024,
    )
}

#[cfg(target_os = "linux")]
fn parse_df_root(raw: &str) -> Option<(f32, f32, f32)> {
    let line = raw.lines().nth(1)?;
    let cols: Vec<&str> = line.split_whitespace().collect();
    let total: f64 = cols.get(1)?.parse().ok()?;
    let used: f64 = cols.get(2)?.parse().ok()?;
    let gib = 1024.0 * 1024.0 * 1024.0;
    let pct = if total > 0.0 {
        (used / total * 100.0) as f32
    } else {
        0.0
    };
    Some(((used / gib) as f32, (total / gib) as f32, pct))
}

#[cfg(target_os = "linux")]
fn read_thermal_temp_c() -> Option<f32> {
    for idx in 0..8 {
        let p = format!("/sys/class/thermal/thermal_zone{idx}/temp");
        if let Ok(raw) = std::fs::read_to_string(&p)
            && let Ok(mc) = raw.trim().parse::<f32>()
            && mc > 1000.0
            && mc < 130_000.0
        {
            return Some(mc / 1000.0);
        }
    }
    None
}

/// Poll a single pull target (supports both `http://` LAN/Tailscale and `https://` Cloudflare Tunnel).
#[must_use]
pub fn poll_target(target: &ProbeTarget, timeout: Duration) -> ServerTelemetryView {
    let t0 = Instant::now();
    match fetch_probe_json(&target.endpoint, &target.token, timeout) {
        Ok(metrics) => {
            let latency_ms = u32::try_from(t0.elapsed().as_millis()).unwrap_or(u32::MAX);
            let region = target
                .region
                .clone()
                .filter(|r| !r.is_empty())
                .or_else(|| (!metrics.region.is_empty()).then(|| metrics.region.clone()));
            let degraded = metrics.cpu_percent >= 90.0
                || metrics.mem_percent >= 92.0
                || metrics.disk_percent >= 92.0
                || latency_ms >= 500;
            let cpu = metrics.cpu_percent;
            ServerTelemetryView {
                id: target.id.clone(),
                name: target.name.clone(),
                region,
                tag: target.tag.clone(),
                status: if degraded {
                    ServerStatus::Degraded
                } else {
                    ServerStatus::Online
                },
                latency_ms,
                metrics: Some(metrics),
                cpu_history: vec![cpu],
                error: None,
            }
        }
        Err(err) => ServerTelemetryView {
            id: target.id.clone(),
            name: target.name.clone(),
            region: target.region.clone(),
            tag: target.tag.clone(),
            status: ServerStatus::Offline,
            latency_ms: 0,
            metrics: None,
            cpu_history: Vec::new(),
            error: Some(err.to_string()),
        },
    }
}

/// Fetch `ProbeMetrics` over either `http://` (zero-dep `TcpStream`) or `https://` (Cloudflare Tunnel via `curl`).
pub fn fetch_probe_json(
    endpoint: &str,
    token: &str,
    timeout: Duration,
) -> NukaResult<ProbeMetrics> {
    let trimmed = endpoint.trim();
    if trimmed.starts_with("https://") {
        fetch_https_json(trimmed, token, timeout)
    } else {
        fetch_http_json(trimmed, token, timeout)
    }
}

/// HTTPS probe fetch for Cloudflare Tunnel endpoints (`https://*.trycloudflare.com/metrics` or custom Zero Trust domains).
pub fn fetch_https_json(
    endpoint: &str,
    token: &str,
    timeout: Duration,
) -> NukaResult<ProbeMetrics> {
    let secs = timeout.as_secs_f32().clamp(0.5, 15.0);
    let mut args = vec![
        "-fsS".to_owned(),
        "--max-time".to_owned(),
        format!("{secs:.1}"),
    ];
    if !token.is_empty() {
        args.push("-H".to_owned());
        args.push(format!("Authorization: Bearer {token}"));
    }
    args.push(endpoint.to_owned());

    let out = Command::new("curl")
        .args(&args)
        .stdin(Stdio::null())
        .output()
        .map_err(|e| NukaError::DaemonUnavailable(format!("invoke curl for '{endpoint}': {e}")))?;
    if !out.status.success() {
        let stderr = String::from_utf8_lossy(&out.stderr).trim().to_owned();
        return Err(NukaError::DaemonUnavailable(format!(
            "https probe '{endpoint}' failed: {stderr}"
        )));
    }
    serde_json::from_slice::<ProbeMetrics>(&out.stdout)
        .map_err(|e| NukaError::ValidationFailed(format!("invalid probe metrics JSON: {e}")))
}

/// Minimal zero-dependency HTTP/1.1 GET client supporting `http://host:port/path`.
pub fn fetch_http_json(endpoint: &str, token: &str, timeout: Duration) -> NukaResult<ProbeMetrics> {
    let stripped = endpoint.trim().strip_prefix("http://").ok_or_else(|| {
        NukaError::ValidationFailed(format!(
            "endpoint '{endpoint}' must start with http:// or https://"
        ))
    })?;
    let (host_port, path) = match stripped.split_once('/') {
        Some((hp, rest)) => (hp, format!("/{rest}")),
        None => (stripped, "/metrics".to_owned()),
    };
    let addr_str = if host_port.contains(':') {
        host_port.to_owned()
    } else {
        format!("{host_port}:9735")
    };
    let addr = addr_str
        .to_socket_addrs()
        .map_err(|e| NukaError::DaemonUnavailable(format!("resolve '{addr_str}': {e}")))?
        .next()
        .ok_or_else(|| NukaError::DaemonUnavailable(format!("no address for '{addr_str}'")))?;

    let mut stream = TcpStream::connect_timeout(&addr, timeout)
        .map_err(|e| NukaError::DaemonUnavailable(format!("connect '{addr_str}': {e}")))?;
    let _ = stream.set_read_timeout(Some(timeout));
    let _ = stream.set_write_timeout(Some(timeout));

    let auth_header = if token.is_empty() {
        String::new()
    } else {
        format!("Authorization: Bearer {token}\r\n")
    };
    let req = format!(
        "GET {path} HTTP/1.1\r\nHost: {host_port}\r\n{auth_header}Connection: close\r\n\r\n"
    );
    stream.write_all(req.as_bytes())?;

    let mut raw = String::new();
    stream.read_to_string(&mut raw)?;
    let (head, body) = raw
        .split_once("\r\n\r\n")
        .or_else(|| raw.split_once("\n\n"))
        .ok_or_else(|| NukaError::Io("malformed HTTP response".to_owned()))?;
    let status_line = head.lines().next().unwrap_or("");
    if !status_line.contains(" 200 ") {
        return Err(NukaError::PermissionDenied(format!(
            "probe returned '{status_line}'"
        )));
    }
    serde_json::from_str::<ProbeMetrics>(body.trim())
        .map_err(|e| NukaError::ValidationFailed(format!("invalid probe metrics JSON: {e}")))
}

/// Run the ultra-lightweight remote server probe HTTP agent (`nuka-probe agent`).
pub fn run_http_agent(bind_addr: &str, token: &str) -> NukaResult<()> {
    let listener = TcpListener::bind(bind_addr)
        .map_err(|e| NukaError::Io(format!("bind '{bind_addr}': {e}")))?;
    let expected_auth = if token.is_empty() {
        None
    } else {
        Some(format!("Bearer {token}"))
    };

    for incoming in listener.incoming() {
        let Ok(mut stream) = incoming else {
            continue;
        };
        let _ = stream.set_read_timeout(Some(Duration::from_secs(2)));
        let _ = handle_agent_connection(&mut stream, expected_auth.as_deref());
    }
    Ok(())
}

pub fn handle_agent_connection(
    stream: &mut TcpStream,
    expected_auth: Option<&str>,
) -> NukaResult<()> {
    let mut reader = BufReader::new(stream.try_clone()?);
    let mut req_line = String::new();
    let _ = reader.read_line(&mut req_line)?;
    let mut auth_header: Option<String> = None;
    loop {
        let mut line = String::new();
        let n = reader.read_line(&mut line)?;
        if n == 0 || line == "\r\n" || line == "\n" {
            break;
        }
        if let Some((k, v)) = line.split_once(':')
            && k.trim().eq_ignore_ascii_case("authorization")
        {
            auth_header = Some(v.trim().to_owned());
        }
    }

    if let Some(expected) = expected_auth
        && auth_header.as_deref() != Some(expected)
    {
        let resp = "HTTP/1.1 401 Unauthorized\r\nContent-Length: 0\r\nConnection: close\r\n\r\n";
        stream.write_all(resp.as_bytes())?;
        return Ok(());
    }

    let body = if req_line.starts_with("GET /health") {
        r#"{"ok":true}"#.to_owned()
    } else {
        let m = sample_local_host();
        serde_json::to_string(&m)?
    };
    let resp = format!(
        "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{body}",
        body.len()
    );
    stream.write_all(resp.as_bytes())?;
    Ok(())
}

/// Run the ServerStatus-style HTTP push ingest receiver (`nuka-probe ingest`).
/// Nodes deployed with `--push https://<desktop-cf-tunnel>/api/v1/ingest` report directly here.
pub fn run_push_ingest_server(bind_addr: &str, token: &str, cache_path: &Path) -> NukaResult<()> {
    let listener = TcpListener::bind(bind_addr)
        .map_err(|e| NukaError::Io(format!("bind ingest '{bind_addr}': {e}")))?;
    let expected_auth = if token.is_empty() {
        None
    } else {
        Some(format!("Bearer {token}"))
    };

    for incoming in listener.incoming() {
        let Ok(mut stream) = incoming else {
            continue;
        };
        let _ = stream.set_read_timeout(Some(Duration::from_secs(3)));
        let _ = handle_ingest_connection(&mut stream, expected_auth.as_deref(), cache_path);
    }
    Ok(())
}

pub fn handle_ingest_connection(
    stream: &mut TcpStream,
    expected_auth: Option<&str>,
    cache_path: &Path,
) -> NukaResult<()> {
    let mut reader = BufReader::new(stream.try_clone()?);
    let mut req_line = String::new();
    let _ = reader.read_line(&mut req_line)?;

    let mut auth_header: Option<String> = None;
    let mut probe_id: Option<String> = None;
    let mut content_len: usize = 0;

    loop {
        let mut line = String::new();
        let n = reader.read_line(&mut line)?;
        if n == 0 || line == "\r\n" || line == "\n" {
            break;
        }
        if let Some((k, v)) = line.split_once(':') {
            let key = k.trim();
            let val = v.trim();
            if key.eq_ignore_ascii_case("authorization") {
                auth_header = Some(val.to_owned());
            } else if key.eq_ignore_ascii_case("x-nuka-probe-id") {
                probe_id = Some(val.to_owned());
            } else if key.eq_ignore_ascii_case("content-length") {
                content_len = val.parse().unwrap_or(0).min(131_072);
            }
        }
    }

    if let Some(expected) = expected_auth
        && auth_header.as_deref() != Some(expected)
    {
        let resp = "HTTP/1.1 401 Unauthorized\r\nContent-Length: 0\r\nConnection: close\r\n\r\n";
        stream.write_all(resp.as_bytes())?;
        return Ok(());
    }

    let mut body_buf = vec![0u8; content_len];
    if content_len > 0 {
        reader.read_exact(&mut body_buf)?;
    }
    let Ok(mut metrics) = serde_json::from_slice::<ProbeMetrics>(&body_buf) else {
        let resp = "HTTP/1.1 400 Bad Request\r\nContent-Length: 0\r\nConnection: close\r\n\r\n";
        stream.write_all(resp.as_bytes())?;
        return Ok(());
    };
    if metrics.timestamp_unix == 0 {
        metrics.timestamp_unix = now_unix();
    }

    let key = probe_id
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| metrics.hostname.clone());
    let mut cache = load_push_cache(cache_path);
    cache.nodes.insert(key, metrics);
    save_push_cache(cache_path, &cache)?;

    let ok_body = r#"{"ok":true}"#;
    let resp = format!(
        "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{ok_body}",
        ok_body.len()
    );
    stream.write_all(resp.as_bytes())?;
    Ok(())
}

#[must_use]
pub fn now_unix() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_or(0, |d| d.as_secs())
}
