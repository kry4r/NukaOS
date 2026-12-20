//! NukaOS Lightweight Server Telemetry Probe Agent & Multi-Server Desktop Collector.
//!
//! Inspired by `cppla/ServerStatus`, supporting:
//! - Pull mode over Cloudflare Tunnel (`https://*.trycloudflare.com` / Zero Trust custom domains) or LAN/Tailscale HTTP
//! - Push mode via `nuka-probe ingest` for NAT/firewalled nodes
//! - One-click remote deployment straight from the NukaOS GitHub repository with automatic `cloudflared` setup

pub mod agent;
pub mod model;

pub use agent::{
    fetch_http_json, fetch_https_json, fetch_probe_json, now_unix, poll_target, run_http_agent,
    run_push_ingest_server, sample_local_host,
};
pub use model::{
    DEFAULT_PROBE_BRANCH, DEFAULT_PROBE_REPO, DeployCmdOptions, PingProbe, ProbeMetrics,
    ProbeTarget, ProbesConfig, ProbesSnapshot, PushIngestCache, ServerStatus, ServerTelemetryView,
    default_probes_config_path, default_push_cache_path, load_probes_config, load_push_cache,
    render_cf_deploy_command, render_remote_install_script, save_probes_config, save_push_cache,
};

use std::collections::{BTreeMap, BTreeSet};
use std::path::Path;
use std::time::Duration;

/// Poll all enabled servers in `cfg` (and merge pushed `ServerStatus` nodes from runtime cache).
#[must_use]
pub fn poll_all_servers(
    cfg: &ProbesConfig,
    histories: &mut BTreeMap<String, Vec<f32>>,
    timeout: Duration,
) -> ProbesSnapshot {
    let push_cache = load_push_cache(&default_push_cache_path());
    poll_all_servers_with_cache(cfg, histories, timeout, &push_cache)
}

/// Testable core aggregator combining configured pull/push servers and runtime push cache.
#[must_use]
pub fn poll_all_servers_with_cache(
    cfg: &ProbesConfig,
    histories: &mut BTreeMap<String, Vec<f32>>,
    timeout: Duration,
    push_cache: &PushIngestCache,
) -> ProbesSnapshot {
    let mut views = Vec::new();
    let mut seen_ids = BTreeSet::new();
    let mut online_count = 0usize;
    let now = now_unix();

    for srv in cfg.servers.iter().filter(|s| s.enabled) {
        seen_ids.insert(srv.id.clone());
        seen_ids.insert(srv.name.clone());

        let mut view = if srv.endpoint.trim().is_empty() {
            build_push_view(srv, push_cache, now)
        } else {
            poll_target(srv, timeout)
        };

        if matches!(view.status, ServerStatus::Online | ServerStatus::Degraded) {
            online_count += 1;
        }
        let hist = histories.entry(srv.id.clone()).or_default();
        if let Some(m) = &view.metrics {
            hist.push(m.cpu_percent);
            if hist.len() > 24 {
                hist.remove(0);
            }
        }
        view.cpu_history.clone_from(hist);
        views.push(view);
    }

    // Surface any pushed nodes not explicitly pre-registered in probes.toml
    for (node_key, metrics) in &push_cache.nodes {
        if seen_ids.contains(node_key) || seen_ids.contains(&metrics.hostname) {
            continue;
        }
        let fresh = now.saturating_sub(metrics.timestamp_unix) <= 35;
        let degraded = metrics.cpu_percent >= 90.0 || metrics.mem_percent >= 92.0;
        let status = if !fresh {
            ServerStatus::Offline
        } else if degraded {
            ServerStatus::Degraded
        } else {
            ServerStatus::Online
        };
        if matches!(status, ServerStatus::Online | ServerStatus::Degraded) {
            online_count += 1;
        }
        let hist = histories.entry(node_key.clone()).or_default();
        hist.push(metrics.cpu_percent);
        if hist.len() > 24 {
            hist.remove(0);
        }
        let first_ping = metrics
            .pings
            .first()
            .map_or(0, |p| latency_to_u32(p.latency_ms));
        views.push(ServerTelemetryView {
            id: node_key.clone(),
            name: node_key.clone(),
            region: (!metrics.region.is_empty()).then(|| metrics.region.clone()),
            tag: Some("push".to_owned()),
            status,
            latency_ms: first_ping,
            metrics: Some(metrics.clone()),
            cpu_history: hist.clone(),
            error: (!fresh).then(|| "push heartbeat stale".to_owned()),
        });
    }

    ProbesSnapshot {
        online_count,
        total_count: views.len(),
        servers: views,
    }
}

fn build_push_view(
    srv: &ProbeTarget,
    push_cache: &PushIngestCache,
    now: u64,
) -> ServerTelemetryView {
    if let Some(m) = push_cache
        .nodes
        .get(&srv.name)
        .or_else(|| push_cache.nodes.get(&srv.id))
    {
        let fresh = now.saturating_sub(m.timestamp_unix) <= 35;
        let degraded = m.cpu_percent >= 90.0 || m.mem_percent >= 92.0 || m.disk_percent >= 92.0;
        let status = if !fresh {
            ServerStatus::Offline
        } else if degraded {
            ServerStatus::Degraded
        } else {
            ServerStatus::Online
        };
        let latency_ms = m.pings.first().map_or(0, |p| latency_to_u32(p.latency_ms));
        ServerTelemetryView {
            id: srv.id.clone(),
            name: srv.name.clone(),
            region: srv
                .region
                .clone()
                .filter(|r| !r.is_empty())
                .or_else(|| (!m.region.is_empty()).then(|| m.region.clone())),
            tag: srv.tag.clone(),
            status,
            latency_ms,
            metrics: Some(m.clone()),
            cpu_history: vec![m.cpu_percent],
            error: (!fresh).then(|| "push heartbeat stale".to_owned()),
        }
    } else {
        ServerTelemetryView {
            id: srv.id.clone(),
            name: srv.name.clone(),
            region: srv.region.clone(),
            tag: srv.tag.clone(),
            status: ServerStatus::Offline,
            latency_ms: 0,
            metrics: None,
            cpu_history: Vec::new(),
            error: Some("awaiting push telemetry".to_owned()),
        }
    }
}

/// Convenience helper for verifying a custom push cache path in tests.
pub fn ingest_once_for_test(
    stream: &mut std::net::TcpStream,
    expected_auth: Option<&str>,
    cache_path: &Path,
) -> nuka_core::NukaResult<()> {
    agent::handle_ingest_connection(stream, expected_auth, cache_path)
}

#[allow(clippy::cast_possible_truncation, clippy::cast_sign_loss)]
fn latency_to_u32(ms: f32) -> u32 {
    if !ms.is_finite() || ms <= 0.0 {
        0
    } else {
        ms.round().min(60_000.0) as u32
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::{Read, Write};
    use std::net::{TcpListener, TcpStream};
    use std::thread;
    use tempfile::tempdir;

    #[test]
    fn agent_serves_authenticated_metrics_and_client_polls_it() {
        let listener = TcpListener::bind("127.0.0.1:0").expect("bind ephemeral port");
        let port = listener.local_addr().unwrap().port();
        let token = "nuka-secret-42";

        let handle = thread::spawn(move || {
            for _ in 0..2 {
                if let Ok((mut s, _)) = listener.accept() {
                    let _ = agent::handle_agent_connection(&mut s, Some("Bearer nuka-secret-42"));
                }
            }
        });

        let endpoint = format!("http://127.0.0.1:{port}/metrics");
        assert!(fetch_http_json(&endpoint, "wrong-token", Duration::from_secs(2)).is_err());

        let metrics = fetch_http_json(&endpoint, token, Duration::from_secs(2)).expect("fetch ok");
        assert!(metrics.cpu_cores >= 1);

        handle.join().unwrap();
    }

    #[test]
    fn push_ingest_stores_serverstatus_metrics_and_surfaces_in_snapshot() {
        let dir = tempdir().unwrap();
        let cache_path = dir.path().join("push-cache.json");
        let cache_for_thread = cache_path.clone();

        let listener = TcpListener::bind("127.0.0.1:0").expect("bind ingest port");
        let port = listener.local_addr().unwrap().port();

        let handle = thread::spawn(move || {
            if let Ok((mut s, _)) = listener.accept() {
                ingest_once_for_test(&mut s, Some("Bearer push-secret"), &cache_for_thread)
                    .unwrap();
            }
        });

        let payload = serde_json::json!({
            "hostname": "hk-edge-01",
            "region": "HK",
            "virt": "kvm",
            "os_pretty": "Debian 12",
            "uptime_secs": 1_234_567,
            "online4": true,
            "online6": true,
            "cpu_percent": 18.5,
            "cpu_cores": 4,
            "load_1m": 0.42,
            "load_5m": 0.35,
            "load_15m": 0.28,
            "mem_used_mib": 1420,
            "mem_total_mib": 4096,
            "mem_percent": 34.7,
            "swap_used_mib": 0,
            "swap_total_mib": 1024,
            "disk_used_gib": 19.2,
            "disk_total_gib": 80.0,
            "disk_percent": 24.0,
            "net_rx_kib_s": 512.0,
            "net_tx_kib_s": 256.0,
            "net_total_rx_gib": 412.6,
            "net_total_tx_gib": 988.4,
            "temp_c": null,
            "tcp_established": 48,
            "tcp_count": 72,
            "udp_count": 14,
            "process_count": 112,
            "thread_count": 298,
            "pings": [
                {"name": "CF", "target": "1.1.1.1", "latency_ms": 4.2, "loss_percent": 0.0},
                {"name": "CN", "target": "223.5.5.5", "latency_ms": 28.4, "loss_percent": 0.0}
            ],
            "timestamp_unix": now_unix()
        })
        .to_string();

        let mut client = TcpStream::connect(format!("127.0.0.1:{port}")).unwrap();
        let req = format!(
            "POST /api/v1/ingest HTTP/1.1\r\nHost: 127.0.0.1\r\nAuthorization: Bearer push-secret\r\nX-Nuka-Probe-Id: hk-edge-01\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{payload}",
            payload.len()
        );
        client.write_all(req.as_bytes()).unwrap();
        let mut resp = String::new();
        client.read_to_string(&mut resp).unwrap();
        assert!(resp.contains("200 OK"));
        handle.join().unwrap();

        let cache = load_push_cache(&cache_path);
        let mut hist = BTreeMap::new();
        let snap = poll_all_servers_with_cache(
            &ProbesConfig::default(),
            &mut hist,
            Duration::from_secs(1),
            &cache,
        );
        assert_eq!(snap.online_count, 1);
        assert_eq!(snap.servers[0].region.as_deref(), Some("HK"));
        assert_eq!(snap.servers[0].metrics.as_ref().unwrap().pings.len(), 2);
    }

    #[test]
    fn generates_cf_tunnel_repo_deploy_command() {
        let cmd = render_cf_deploy_command(&DeployCmdOptions {
            server_name: "hk-prod-01",
            region: "HK",
            token: "tok-abc",
            port: 9735,
            cf_tunnel: true,
            cf_token: None,
            cf_hostname: None,
            push_url: None,
            repo: DEFAULT_PROBE_REPO,
            branch: DEFAULT_PROBE_BRANCH,
        });
        assert!(
            cmd.contains("https://raw.githubusercontent.com/kry4r/NukaOS/main/probe/deploy.sh")
        );
        assert!(cmd.contains("--cf-tunnel"));
        assert!(cmd.contains("--region 'HK'"));
        assert!(cmd.contains("--token 'tok-abc'"));
    }
}
