use std::collections::BTreeMap;
use std::process::ExitCode;
use std::thread;
use std::time::Duration;

use clap::{Parser, Subcommand};
use nuka_probe::{
    DEFAULT_PROBE_BRANCH, DEFAULT_PROBE_REPO, DeployCmdOptions, ProbeTarget,
    default_probes_config_path, default_push_cache_path, load_probes_config, poll_all_servers,
    render_cf_deploy_command, render_remote_install_script, run_http_agent, run_push_ingest_server,
    sample_local_host, save_probes_config,
};

#[derive(Debug, Parser)]
#[command(
    name = "nuka-probe",
    version,
    about = "ServerStatus-inspired probe agent, CF Tunnel deployer & desktop telemetry collector"
)]
struct Cli {
    #[command(subcommand)]
    command: Command,
}

#[derive(Debug, Subcommand)]
enum Command {
    /// Run lightweight HTTP telemetry agent on a remote Linux server.
    Agent {
        #[arg(long, default_value = "127.0.0.1:9735")]
        listen: String,
        #[arg(long, default_value = "")]
        token: String,
    },
    /// Run ServerStatus-style HTTP push ingest receiver on the NukaOS desktop.
    Ingest {
        #[arg(long, default_value = "127.0.0.1:9736")]
        listen: String,
        #[arg(long, default_value = "")]
        token: String,
    },
    /// Sample local host telemetry once as JSON.
    Sample {
        #[arg(long)]
        json: bool,
    },
    /// Register a remote probed server (`https://*.trycloudflare.com/metrics` or `http://...`).
    Add {
        name: String,
        #[arg(default_value = "")]
        endpoint: String,
        #[arg(long, default_value = "")]
        token: String,
        #[arg(long)]
        region: Option<String>,
        #[arg(long)]
        tag: Option<String>,
    },
    /// Remove a server by ID or name.
    Remove { id: String },
    /// Poll all configured servers once and print telemetry snapshot.
    Status {
        #[arg(long)]
        json: bool,
    },
    /// Continuously stream server telemetry snapshots as newline-delimited JSON.
    Watch {
        #[arg(long, default_value_t = 3000)]
        interval_ms: u64,
    },
    /// Generate one-click repo + automatic Cloudflare Tunnel deployment command for a remote server.
    DeployCmd {
        #[arg(long, default_value = "hk-prod-01")]
        name: String,
        #[arg(long, default_value = "")]
        region: String,
        #[arg(long, default_value = "")]
        token: String,
        #[arg(long, default_value_t = 9735)]
        port: u16,
        #[arg(long, default_value_t = true)]
        cf_tunnel: bool,
        #[arg(long)]
        cf_token: Option<String>,
        #[arg(long)]
        cf_hostname: Option<String>,
        #[arg(long)]
        push: Option<String>,
        #[arg(long, default_value = DEFAULT_PROBE_REPO)]
        repo: String,
        #[arg(long, default_value = DEFAULT_PROBE_BRANCH)]
        branch: String,
    },
    /// Print ready-to-paste remote Linux server installation script.
    InstallScript {
        #[arg(long, default_value = "node-01")]
        name: String,
        #[arg(long, default_value_t = 9735)]
        port: u16,
        #[arg(long, default_value = "change-me-token")]
        token: String,
    },
}

#[allow(clippy::too_many_lines)]
fn main() -> ExitCode {
    let cli = Cli::parse();
    let cfg_path = default_probes_config_path();

    let res: Result<(), String> = match cli.command {
        Command::Agent { listen, token } => {
            run_http_agent(&listen, &token).map_err(|e| e.to_string())
        }
        Command::Ingest { listen, token } => {
            run_push_ingest_server(&listen, &token, &default_push_cache_path())
                .map_err(|e| e.to_string())
        }
        Command::Sample { json } => {
            let m = sample_local_host();
            if json {
                serde_json::to_string_pretty(&m)
                    .map_err(|e| e.to_string())
                    .map(|s| println!("{s}"))
            } else {
                println!(
                    "{} cpu={:.1}% mem={}/{}MiB disk={:.1}%",
                    m.hostname, m.cpu_percent, m.mem_used_mib, m.mem_total_mib, m.disk_percent
                );
                Ok(())
            }
        }
        Command::Add {
            name,
            endpoint,
            token,
            region,
            tag,
        } => load_probes_config(&cfg_path)
            .map_err(|e| e.to_string())
            .and_then(|mut cfg| {
                let id = name
                    .to_ascii_lowercase()
                    .chars()
                    .map(|c| if c.is_ascii_alphanumeric() { c } else { '-' })
                    .collect::<String>();
                cfg.servers.retain(|s| s.id != id);
                cfg.servers.push(ProbeTarget {
                    id: id.clone(),
                    name,
                    endpoint,
                    token,
                    region: region.map(|r| r.to_ascii_uppercase()),
                    tag,
                    enabled: true,
                });
                save_probes_config(&cfg_path, &cfg).map_err(|e| e.to_string())?;
                println!("[OK] Registered probe target '{id}'");
                Ok(())
            }),
        Command::Remove { id } => load_probes_config(&cfg_path)
            .map_err(|e| e.to_string())
            .and_then(|mut cfg| {
                let before = cfg.servers.len();
                cfg.servers.retain(|s| s.id != id && s.name != id);
                if cfg.servers.len() == before {
                    return Err(format!("server '{id}' not found"));
                }
                save_probes_config(&cfg_path, &cfg).map_err(|e| e.to_string())
            }),
        Command::Status { json } => load_probes_config(&cfg_path)
            .map_err(|e| e.to_string())
            .and_then(|cfg| {
                let mut hist = BTreeMap::new();
                let snap = poll_all_servers(&cfg, &mut hist, Duration::from_millis(2200));
                if json {
                    println!(
                        "{}",
                        serde_json::to_string_pretty(&snap).map_err(|e| e.to_string())?
                    );
                } else {
                    println!("Servers online: {}/{}", snap.online_count, snap.total_count);
                    for s in &snap.servers {
                        let reg = s.region.as_deref().unwrap_or("--");
                        println!(
                            "  [{reg:<4}] {:<18} {:?} {}ms",
                            s.name, s.status, s.latency_ms
                        );
                    }
                }
                Ok(())
            }),
        Command::Watch { interval_ms } => {
            let step = Duration::from_millis(interval_ms.clamp(1000, 60_000));
            let mut histories = BTreeMap::new();
            loop {
                let cfg = load_probes_config(&cfg_path).unwrap_or_default();
                let snap = poll_all_servers(&cfg, &mut histories, Duration::from_millis(2200));
                if let Ok(line) = serde_json::to_string(&snap) {
                    println!("{line}");
                }
                thread::sleep(step);
            }
        }
        Command::DeployCmd {
            name,
            region,
            token,
            port,
            cf_tunnel,
            cf_token,
            cf_hostname,
            push,
            repo,
            branch,
        } => {
            let cmd = render_cf_deploy_command(&DeployCmdOptions {
                server_name: &name,
                region: &region,
                token: &token,
                port,
                cf_tunnel,
                cf_token: cf_token.as_deref(),
                cf_hostname: cf_hostname.as_deref(),
                push_url: push.as_deref(),
                repo: &repo,
                branch: &branch,
            });
            println!("{cmd}");
            Ok(())
        }
        Command::InstallScript { name, port, token } => {
            print!("{}", render_remote_install_script(&name, port, &token));
            Ok(())
        }
    };

    match res {
        Ok(()) => ExitCode::SUCCESS,
        Err(msg) => {
            eprintln!("nuka-probe: {msg}");
            ExitCode::FAILURE
        }
    }
}
