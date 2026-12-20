use std::collections::BTreeMap;
use std::fs;
use std::io::Write;
use std::path::{Path, PathBuf};

use nuka_core::{NukaError, NukaPaths, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use tempfile::NamedTempFile;

pub const DEFAULT_PROBE_REPO: &str = "kry4r/NukaOS";
pub const DEFAULT_PROBE_BRANCH: &str = "main";

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "lowercase")]
pub enum ServerStatus {
    Online,
    Degraded,
    Offline,
}

/// Multi-target TCP ping probe entry (modeled on `cppla/ServerStatus` tri-network pings).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct PingProbe {
    pub name: String,
    #[serde(default)]
    pub target: String,
    #[serde(default)]
    pub latency_ms: f32,
    #[serde(default)]
    pub loss_percent: f32,
}

/// Real-time ServerStatus-grade telemetry payload emitted by `probe/agent.py` or `nuka-probe agent`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, JsonSchema)]
pub struct ProbeMetrics {
    pub hostname: String,
    #[serde(default)]
    pub region: String,
    #[serde(default)]
    pub virt: String,
    pub os_pretty: String,
    pub uptime_secs: u64,
    #[serde(default = "default_true")]
    pub online4: bool,
    #[serde(default)]
    pub online6: bool,
    pub cpu_percent: f32,
    pub cpu_cores: u32,
    pub load_1m: f32,
    pub load_5m: f32,
    #[serde(default)]
    pub load_15m: f32,
    pub mem_used_mib: u64,
    pub mem_total_mib: u64,
    pub mem_percent: f32,
    #[serde(default)]
    pub swap_used_mib: u64,
    #[serde(default)]
    pub swap_total_mib: u64,
    pub disk_used_gib: f32,
    pub disk_total_gib: f32,
    pub disk_percent: f32,
    pub net_rx_kib_s: f32,
    pub net_tx_kib_s: f32,
    #[serde(default)]
    pub net_total_rx_gib: f32,
    #[serde(default)]
    pub net_total_tx_gib: f32,
    pub temp_c: Option<f32>,
    #[serde(default)]
    pub tcp_established: u32,
    #[serde(default)]
    pub tcp_count: u32,
    #[serde(default)]
    pub udp_count: u32,
    #[serde(default)]
    pub process_count: u32,
    #[serde(default)]
    pub thread_count: u32,
    #[serde(default)]
    pub pings: Vec<PingProbe>,
    pub timestamp_unix: u64,
}

/// Configured remote server entry in `~/.config/nuka/probes.toml`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ProbeTarget {
    pub id: String,
    pub name: String,
    /// Pull endpoint (`https://<cf-tunnel>/metrics` or `http://<ip>:9735/metrics`; empty for push-only).
    #[serde(default)]
    pub endpoint: String,
    /// Shared Bearer token authenticating both pull & push requests.
    #[serde(default)]
    pub token: String,
    #[serde(default)]
    pub region: Option<String>,
    #[serde(default)]
    pub tag: Option<String>,
    #[serde(default = "default_true")]
    pub enabled: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize, JsonSchema)]
pub struct ProbesConfig {
    #[serde(default = "default_schema_version")]
    pub schema_version: u16,
    #[serde(default = "default_poll_ms")]
    pub poll_interval_ms: u64,
    #[serde(default = "default_ingest_port")]
    pub ingest_port: u16,
    #[serde(default)]
    pub servers: Vec<ProbeTarget>,
}

impl Default for ProbesConfig {
    fn default() -> Self {
        Self {
            schema_version: 1,
            poll_interval_ms: 3000,
            ingest_port: 9736,
            servers: Vec::new(),
        }
    }
}

/// Live server snapshot aggregated for the `nuka-probes` QML panel.
#[derive(Debug, Clone, Serialize, Deserialize, JsonSchema)]
pub struct ServerTelemetryView {
    pub id: String,
    pub name: String,
    pub region: Option<String>,
    pub tag: Option<String>,
    pub status: ServerStatus,
    pub latency_ms: u32,
    pub metrics: Option<ProbeMetrics>,
    pub cpu_history: Vec<f32>,
    pub error: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize, JsonSchema)]
pub struct ProbesSnapshot {
    pub online_count: usize,
    pub total_count: usize,
    pub servers: Vec<ServerTelemetryView>,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct PushIngestCache {
    pub nodes: BTreeMap<String, ProbeMetrics>,
}

#[must_use]
pub fn default_probes_config_path() -> PathBuf {
    NukaPaths::standard().user_config_dir.join("probes.toml")
}

#[must_use]
pub fn default_push_cache_path() -> PathBuf {
    NukaPaths::standard()
        .user_runtime_dir
        .join("probes-push-cache.json")
}

pub fn load_probes_config(path: &Path) -> NukaResult<ProbesConfig> {
    if !path.is_file() {
        return Ok(ProbesConfig::default());
    }
    let raw = fs::read_to_string(path)?;
    toml::from_str(&raw).map_err(|e| NukaError::ValidationFailed(e.to_string()))
}

pub fn save_probes_config(path: &Path, cfg: &ProbesConfig) -> NukaResult<()> {
    let body =
        toml::to_string_pretty(cfg).map_err(|e| NukaError::ValidationFailed(e.to_string()))?;
    atomic_write(path, body.as_bytes())
}

#[must_use]
pub fn load_push_cache(path: &Path) -> PushIngestCache {
    if !path.is_file() {
        return PushIngestCache::default();
    }
    fs::read_to_string(path)
        .ok()
        .and_then(|raw| serde_json::from_str(&raw).ok())
        .unwrap_or_default()
}

pub fn save_push_cache(path: &Path, cache: &PushIngestCache) -> NukaResult<()> {
    let body = serde_json::to_string_pretty(cache)?;
    atomic_write(path, body.as_bytes())
}

/// Options for rendering the one-click repo + Cloudflare Tunnel deployment command.
#[derive(Debug, Clone)]
pub struct DeployCmdOptions<'a> {
    pub server_name: &'a str,
    pub region: &'a str,
    pub token: &'a str,
    pub port: u16,
    pub cf_tunnel: bool,
    pub cf_token: Option<&'a str>,
    pub cf_hostname: Option<&'a str>,
    pub push_url: Option<&'a str>,
    pub repo: &'a str,
    pub branch: &'a str,
}

/// Build the one-click `curl | sudo bash` command that deploys directly from NukaOS GitHub repo
/// and automatically installs + configures `cloudflared` (Quick Tunnel or Named Zero Trust Tunnel).
#[must_use]
pub fn render_cf_deploy_command(opts: &DeployCmdOptions<'_>) -> String {
    let mut parts = vec![
        format!(
            "curl -fsSL https://raw.githubusercontent.com/{}/{}/probe/deploy.sh | sudo bash -s --",
            opts.repo, opts.branch
        ),
        format!("--name '{}'", shell_escape(opts.server_name)),
    ];
    if !opts.region.trim().is_empty() {
        parts.push(format!("--region '{}'", shell_escape(opts.region)));
    }
    if !opts.token.trim().is_empty() {
        parts.push(format!("--token '{}'", shell_escape(opts.token)));
    }
    if opts.port != 9735 {
        parts.push(format!("--port {}", opts.port));
    }
    if let Some(cf_tok) = opts.cf_token.filter(|s| !s.trim().is_empty()) {
        parts.push(format!("--cf-token '{}'", shell_escape(cf_tok)));
        if let Some(cf_host) = opts.cf_hostname.filter(|s| !s.trim().is_empty()) {
            parts.push(format!("--cf-hostname '{}'", shell_escape(cf_host)));
        }
    } else if opts.cf_tunnel {
        parts.push("--cf-tunnel".to_owned());
    }
    if let Some(push) = opts.push_url.filter(|s| !s.trim().is_empty()) {
        parts.push(format!("--push '{}'", shell_escape(push)));
    }
    parts.join(" ")
}

/// Render a standalone one-click Linux deployment script delegating to the NukaOS repo installer
/// with Cloudflare Tunnel enabled by default.
#[must_use]
pub fn render_remote_install_script(server_name: &str, listen_port: u16, token: &str) -> String {
    let cmd = render_cf_deploy_command(&DeployCmdOptions {
        server_name,
        region: "",
        token,
        port: listen_port,
        cf_tunnel: true,
        cf_token: None,
        cf_hostname: None,
        push_url: None,
        repo: DEFAULT_PROBE_REPO,
        branch: DEFAULT_PROBE_BRANCH,
    });
    format!(
        "#!/usr/bin/env bash\n# NukaOS ServerStatus-inspired Probe + Cloudflare Tunnel Installer ({server_name})\nset -euo pipefail\n{cmd}\n"
    )
}

fn shell_escape(input: &str) -> String {
    input.replace('\'', "'\\''")
}

fn atomic_write(dest: &Path, data: &[u8]) -> NukaResult<()> {
    let parent = dest
        .parent()
        .filter(|p| !p.as_os_str().is_empty())
        .unwrap_or_else(|| Path::new("."));
    fs::create_dir_all(parent)?;
    let mut tmp = NamedTempFile::new_in(parent)?;
    tmp.write_all(data)?;
    tmp.as_file().sync_all()?;
    tmp.persist(dest)
        .map_err(|e| NukaError::Io(format!("persist '{}': {}", dest.display(), e.error)))?;
    Ok(())
}

const fn default_true() -> bool {
    true
}

const fn default_schema_version() -> u16 {
    1
}

const fn default_poll_ms() -> u64 {
    3000
}

const fn default_ingest_port() -> u16 {
    9736
}
