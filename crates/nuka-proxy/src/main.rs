use std::io::{self, Write};
use std::path::{Path, PathBuf};
use std::process::ExitCode;
use std::thread;
use std::time::Duration;

use clap::{ArgAction, Parser, Subcommand, ValueEnum};
use nuka_core::{NukaPaths, export_json_schema};
use nuka_proxy::model::{DEFAULT_RUNTIME_YAML, DEFAULT_UDS_PATH, DEFAULT_WORK_DIR};
use nuka_proxy::{
    LiveGroupsSnapshot, LiveProxyGroup, MatchType, MihomoCliChecker, MihomoClient, ProxyChain,
    ProxyMode, ProxyPolicyConfig, ProxyStatusSnapshot, QuickRule, UdsMihomoClient,
    apply_runtime_transactional, compile_policy_with_profiles, detect_local_clash_profiles,
    import_clash_subscription_url, import_clash_yaml_file, inspect_active_profile,
    load_nodes_from_policy, refresh_subscription_profile,
};

#[derive(Debug, Parser)]
#[command(
    name = "nuka-proxy",
    version,
    about = "NukaOS built-in Mihomo (Clash.Meta) YAML compiler, profile manager, and UDS controller"
)]
struct Cli {
    /// Path to declarative proxy core config TOML
    #[arg(long, global = true, default_value = "/etc/nuka/proxy/policy.toml")]
    policy: PathBuf,

    /// Path to Mihomo Unix Domain Socket controller
    #[arg(long, global = true, default_value = DEFAULT_UDS_PATH)]
    uds: PathBuf,

    #[command(subcommand)]
    command: Command,
}

#[derive(Debug, Clone, Copy, ValueEnum)]
enum CliMatchType {
    Domain,
    DomainSuffix,
    DomainKeyword,
    IpCidr,
    ProcessName,
}

impl From<CliMatchType> for MatchType {
    fn from(value: CliMatchType) -> Self {
        match value {
            CliMatchType::Domain => Self::Domain,
            CliMatchType::DomainSuffix => Self::DomainSuffix,
            CliMatchType::DomainKeyword => Self::DomainKeyword,
            CliMatchType::IpCidr => Self::IpCidr,
            CliMatchType::ProcessName => Self::ProcessName,
        }
    }
}

#[allow(clippy::struct_excessive_bools)]
#[derive(Debug, clap::Args)]
struct ApplyArgs {
    #[arg(long, default_value = DEFAULT_RUNTIME_YAML)]
    runtime: PathBuf,
    #[arg(long, default_value = DEFAULT_WORK_DIR)]
    work_dir: PathBuf,
    #[arg(long)]
    skip_preflight: bool,
    #[arg(long)]
    no_reload: bool,
    #[arg(long)]
    dry_run: bool,
    #[arg(long)]
    json: bool,
}

#[derive(Debug, clap::Args)]
struct AddRuleArgs {
    #[arg(long)]
    id: String,
    #[arg(long = "type")]
    match_type: CliMatchType,
    #[arg(long)]
    pattern: String,
    #[arg(long)]
    target: String,
    #[arg(long)]
    comment: Option<String>,
}

#[derive(Debug, clap::Args)]
struct AddChainArgs {
    #[arg(long)]
    id: String,
    #[arg(long)]
    name: String,
    #[arg(long)]
    entry: String,
    #[arg(long, default_value = "socks5")]
    exit_type: String,
    #[arg(long)]
    server: String,
    #[arg(long)]
    port: u16,
    #[arg(long)]
    username: Option<String>,
    #[arg(long)]
    password: Option<String>,
    #[arg(long)]
    tls: bool,
}

#[derive(Debug, clap::Args)]
struct CoreConfigArgs {
    #[arg(long, action = ArgAction::Set)]
    tun: Option<bool>,
    #[arg(long)]
    tun_stack: Option<String>,
    #[arg(long)]
    mixed_port: Option<u16>,
    #[arg(long, action = ArgAction::Set)]
    allow_lan: Option<bool>,
    #[arg(long, action = ArgAction::Set)]
    ipv6: Option<bool>,
    #[arg(long)]
    log_level: Option<String>,
    /// Also patch live Mihomo via UDS immediately
    #[arg(long)]
    live: bool,
    #[arg(long)]
    json: bool,
}

#[derive(Debug, clap::Args)]
struct DirectPresetsArgs {
    /// Toggle built-in remote desktop & P2P process direct bypass (`uuyc`, `sunshine`, `rustdesk`, ...)
    #[arg(long, action = ArgAction::Set)]
    remote_desktop_p2p: Option<bool>,
    /// Add an intranet `DOMAIN-SUFFIX` forced `DIRECT`
    #[arg(long)]
    add_intranet: Option<String>,
    /// Remove an intranet `DOMAIN-SUFFIX`
    #[arg(long)]
    remove_intranet: Option<String>,
    /// Add a custom `PROCESS-NAME` forced `DIRECT`
    #[arg(long)]
    add_process: Option<String>,
    /// Remove a custom `PROCESS-NAME`
    #[arg(long)]
    remove_process: Option<String>,
    #[arg(long)]
    json: bool,
}

#[derive(Debug, Subcommand)]
enum Command {
    /// Validate proxy config and active Clash YAML compilation
    Validate {
        #[arg(long)]
        json: bool,
    },
    /// Compile active Clash YAML + core runtime settings into Mihomo runtime.yaml
    Compile {
        #[arg(long)]
        output: Option<PathBuf>,
    },
    /// Stage, preflight (`mihomo -t`), atomically install, and hot-reload runtime.yaml
    Apply(ApplyArgs),
    /// Query live Mihomo status (supports `--watch --json` stream for Quickshell `ProxyCapsule`)
    Status {
        #[arg(long)]
        watch: bool,
        #[arg(long, default_value_t = 2000)]
        interval_ms: u64,
        #[arg(long)]
        json: bool,
    },
    /// List proxy groups & nodes (live Mihomo when running, else parsed from active Clash YAML)
    Groups {
        #[arg(long)]
        json: bool,
    },
    /// Run live Mihomo latency test for a proxy group
    TestDelay {
        group: String,
        #[arg(long, default_value = "https://www.gstatic.com/generate_204")]
        url: String,
        #[arg(long, default_value_t = 5000)]
        timeout_ms: u32,
        #[arg(long)]
        json: bool,
    },
    /// Query live Mihomo connections and upload/download totals
    Connections {
        #[arg(long)]
        json: bool,
    },
    /// Close a specific Mihomo connection (`--id`) or all connections
    CloseConnections {
        #[arg(long)]
        id: Option<String>,
    },
    /// Query live Mihomo rules loaded from the active YAML
    LiveRules {
        #[arg(long)]
        json: bool,
    },
    /// Update Mihomo core runtime settings (TUN, mixed-port, allow-lan, IPv6, tun-stack)
    CoreConfig(CoreConfigArgs),
    /// Flush Mihomo Fake-IP DNS cache
    FlushFakeip,
    /// Set or cycle routing mode (`rule`, `global`, `direct`, or `--cycle`)
    Mode {
        value: Option<String>,
        #[arg(long)]
        cycle: bool,
    },
    /// Switch active outbound node in any Mihomo proxy group defined in the YAML
    Switch { group: String, node: String },
    /// List optional user override rules prepended above the YAML's rules
    ListRules {
        #[arg(long)]
        json: bool,
    },
    /// Append or update an optional override rule
    AddRule(AddRuleArgs),
    /// Enable or disable an override rule by ID
    ToggleRule {
        id: String,
        #[arg(long, action = ArgAction::Set)]
        enabled: bool,
    },
    /// Remove an override rule by ID
    RemoveRule { id: String },
    /// Inspect or modify persistent direct-bypass presets (remote desktop P2P & intranet DIRECT rules)
    DirectPresets(DirectPresetsArgs),
    /// List configured multi-hop chained proxies (`dialer-proxy`)
    ListChains {
        #[arg(long)]
        json: bool,
    },
    /// Add or update a chained proxy (`entry` hop -> `exit` server)
    AddChain(AddChainArgs),
    /// Enable or disable a chained proxy by ID
    ToggleChain {
        id: String,
        #[arg(long, action = ArgAction::Set)]
        enabled: bool,
    },
    /// Remove a chained proxy by ID
    RemoveChain { id: String },
    /// Auto-detect local Clash / Clash Verge / `FlClash` / Mihomo YAML profiles on this machine
    DetectClash {
        #[arg(long)]
        home: Option<PathBuf>,
        #[arg(long)]
        json: bool,
    },
    /// Import a local Clash / Mihomo YAML file and set it active (lossless YAML preservation)
    ImportYaml {
        path: PathBuf,
        #[arg(long)]
        name: Option<String>,
        #[arg(long)]
        import_rules: bool,
        #[arg(long)]
        json: bool,
    },
    /// Download a remote Clash / Mihomo YAML subscription URL and set it active
    AddSubscription {
        #[arg(long)]
        name: String,
        #[arg(long)]
        url: String,
        #[arg(long)]
        json: bool,
    },
    /// Refresh an existing subscription-backed profile from its remote URL
    UpdateProfile {
        id: String,
        #[arg(long)]
        json: bool,
    },
    /// Switch the active Clash YAML profile by ID
    UseProfile {
        id: String,
        #[arg(long)]
        json: bool,
    },
    /// List imported Clash YAML profiles
    ListProfiles {
        #[arg(long)]
        json: bool,
    },
    /// Remove a Clash YAML profile by ID
    RemoveProfile { id: String },
    /// List all outbound nodes from the active Clash YAML profile and chains
    ListNodes {
        #[arg(long)]
        json: bool,
    },
    /// Export JSON Schema for `ProxyPolicyConfig`
    Schema,
}

fn user_mode_override_path() -> PathBuf {
    NukaPaths::home_dir().join(".config/nuka/proxy-mode")
}

fn read_user_mode_override() -> Option<ProxyMode> {
    let raw = std::fs::read_to_string(user_mode_override_path()).ok()?;
    ProxyMode::parse_loose(raw.trim()).ok()
}

fn write_user_mode_override(mode: ProxyMode) {
    let path = user_mode_override_path();
    if let Some(parent) = path.parent() {
        let _ = std::fs::create_dir_all(parent);
    }
    let _ = std::fs::write(&path, format!("{}\n", mode.as_str()));
}

fn load_or_default_policy(path: &Path) -> Result<ProxyPolicyConfig, Box<dyn std::error::Error>> {
    let mut policy = if path.exists() {
        ProxyPolicyConfig::load(path)?
    } else {
        ProxyPolicyConfig::default()
    };
    if let Some(ov) = read_user_mode_override() {
        policy.mode = ov;
    }
    Ok(policy)
}

fn handle_status(
    policy_path: &Path,
    client: &UdsMihomoClient,
    uds_path: &Path,
    watch: bool,
    interval_ms: u64,
    json: bool,
) -> Result<(), Box<dyn std::error::Error>> {
    let emit = || -> Result<bool, Box<dyn std::error::Error>> {
        let snap = client.status().unwrap_or_else(|_| {
            let mut offline = ProxyStatusSnapshot::offline();
            if let Ok(policy) = load_or_default_policy(policy_path) {
                policy.mode.display_label().clone_into(&mut offline.mode);
                offline.tun_enabled = Some(policy.tun_enabled);
                if let Ok(Some(parsed)) = inspect_active_profile(&policy, policy_path) {
                    for g in &parsed.groups {
                        offline.group_order.push(g.name.clone());
                        let sel = g
                            .now
                            .clone()
                            .or_else(|| g.proxies.first().cloned())
                            .unwrap_or_else(|| "DIRECT".into());
                        offline.groups.insert(g.name.clone(), sel);
                    }
                    if let Some(first_group) = parsed.groups.first() {
                        offline.active_group.clone_from(&first_group.name);
                        offline.active_node = offline
                            .groups
                            .get(&first_group.name)
                            .cloned()
                            .unwrap_or_default();
                    }
                    offline.nodes = parsed
                        .nodes
                        .iter()
                        .take(16)
                        .map(|n| nuka_proxy::ProxyNodeStatus {
                            name: n.name.clone(),
                            delay: 0,
                            proxy_type: n.proxy_type.clone(),
                        })
                        .collect();
                }
            } else {
                offline.mode = "Rule".into();
            }
            offline
        });
        let line = if json {
            serde_json::to_string(&snap)?
        } else if snap.connected {
            format!(
                "Mihomo {} | mode={} | group={} | node={} | delay={}ms",
                snap.version, snap.mode, snap.active_group, snap.active_node, snap.latency_ms
            )
        } else {
            format!(
                "Mihomo Offline | mode={} (socket: {})",
                snap.mode,
                uds_path.display()
            )
        };
        let mut stdout = io::stdout().lock();
        if let Err(err) = writeln!(stdout, "{line}").and_then(|()| stdout.flush()) {
            if err.kind() == io::ErrorKind::BrokenPipe {
                return Ok(false);
            }
            return Err(err.into());
        }
        Ok(true)
    };

    if watch {
        let wait = Duration::from_millis(interval_ms.max(250));
        loop {
            if !emit()? {
                return Ok(());
            }
            thread::sleep(wait);
        }
    }
    let _ = emit()?;
    Ok(())
}

fn handle_groups(
    policy_path: &Path,
    client: &UdsMihomoClient,
    json: bool,
) -> Result<(), Box<dyn std::error::Error>> {
    let snap = match client.live_groups() {
        Ok(live) if live.connected => live,
        _ => {
            // Fall back to parsing the active Clash YAML so Settings can render groups even offline
            let policy = load_or_default_policy(policy_path)?;
            let mut fallback = LiveGroupsSnapshot {
                connected: false,
                mode: policy.mode.display_label().to_owned(),
                version: String::new(),
                ..Default::default()
            };
            if let Some(parsed) = inspect_active_profile(&policy, policy_path)? {
                for node in &parsed.nodes {
                    fallback
                        .node_types
                        .insert(node.name.clone(), node.proxy_type.clone());
                }
                for g in parsed.groups {
                    fallback.groups.push(LiveProxyGroup {
                        name: g.name,
                        group_type: g.group_type,
                        now: g.now.unwrap_or_else(|| "DIRECT".into()),
                        all: g.proxies,
                    });
                }
            }
            fallback
        }
    };

    if json {
        println!("{}", serde_json::to_string_pretty(&snap)?);
    } else if snap.groups.is_empty() {
        println!("No proxy groups available. Import a Clash YAML profile first.");
    } else {
        for g in &snap.groups {
            println!(
                "{:<18} ({:<10}) now={:<24} [{} nodes]",
                g.name,
                g.group_type,
                g.now,
                g.all.len()
            );
        }
    }
    Ok(())
}

fn handle_apply(
    policy_path: &Path,
    args: &ApplyArgs,
    client: &UdsMihomoClient,
) -> Result<(), Box<dyn std::error::Error>> {
    let policy = load_or_default_policy(policy_path)?;
    let yaml = compile_policy_with_profiles(&policy, policy_path, &[])?;
    if args.dry_run {
        if args.json {
            println!(
                "{}",
                serde_json::to_string_pretty(&serde_json::json!({
                    "dry_run": true,
                    "runtime_path": args.runtime,
                    "yaml_bytes": yaml.len(),
                }))?
            );
        } else {
            print!("{yaml}");
        }
        return Ok(());
    }

    let checker = MihomoCliChecker;
    let outcome = apply_runtime_transactional(
        &yaml,
        &args.runtime,
        &args.work_dir,
        if args.skip_preflight {
            None
        } else {
            Some(&checker)
        },
        if args.no_reload { None } else { Some(client) },
    )?;
    if args.json {
        println!("{}", serde_json::to_string_pretty(&outcome)?);
    } else {
        println!(
            "Applied {} (preflight={}, reloaded={}, sha256={})",
            outcome.runtime_path.display(),
            outcome.preflight_passed,
            outcome.reloaded,
            &outcome.sha256[..12]
        );
    }
    Ok(())
}

fn handle_validate(policy_path: &Path, json: bool) -> Result<(), Box<dyn std::error::Error>> {
    let policy = load_or_default_policy(policy_path)?;
    policy.validate()?;
    let yaml = compile_policy_with_profiles(&policy, policy_path, &[])?;
    let (nodes, _) = load_nodes_from_policy(&policy, policy_path)?;
    let active_name = policy.active_profile().map(|p| p.name.clone());
    if json {
        println!(
            "{}",
            serde_json::to_string_pretty(&serde_json::json!({
                "valid": true,
                "mode": policy.mode,
                "tun_enabled": policy.tun_enabled,
                "active_profile": active_name,
                "local_profiles": policy.local_profiles.len(),
                "nodes": nodes.len(),
                "quick_rules": policy.quick_rules.len(),
                "yaml_bytes": yaml.len(),
            }))?
        );
    } else {
        println!(
            "[PASS] proxy config valid (mode={}, tun={}, active_profile={}, profiles={}, nodes={}, override_rules={}, compiled={} bytes)",
            policy.mode.as_str(),
            policy.tun_enabled,
            active_name.as_deref().unwrap_or("none"),
            policy.local_profiles.len(),
            nodes.len(),
            policy.quick_rules.len(),
            yaml.len()
        );
    }
    Ok(())
}

fn handle_core_config(
    policy_path: &Path,
    args: &CoreConfigArgs,
    client: &UdsMihomoClient,
) -> Result<(), Box<dyn std::error::Error>> {
    let mut policy = load_or_default_policy(policy_path)?;
    let mut patch = serde_json::Map::new();
    if let Some(tun) = args.tun {
        policy.tun_enabled = tun;
        patch.insert("tun".into(), serde_json::json!({ "enable": tun }));
    }
    if let Some(ref stack) = args.tun_stack {
        policy.tun_stack = stack.trim().to_ascii_lowercase();
    }
    if let Some(port) = args.mixed_port {
        policy.mixed_port = port;
        patch.insert("mixed-port".into(), serde_json::json!(port));
    }
    if let Some(allow_lan) = args.allow_lan {
        policy.allow_lan = allow_lan;
        patch.insert("allow-lan".into(), serde_json::json!(allow_lan));
    }
    if let Some(ipv6) = args.ipv6 {
        policy.ipv6 = ipv6;
        patch.insert("ipv6".into(), serde_json::json!(ipv6));
    }
    if let Some(ref lvl) = args.log_level {
        policy.log_level = lvl.trim().to_ascii_lowercase();
        patch.insert("log-level".into(), serde_json::json!(policy.log_level));
    }
    policy.save(policy_path)?;

    let mut live_patched = false;
    if args.live && !patch.is_empty() {
        live_patched = client
            .patch_config(&serde_json::Value::Object(patch))
            .is_ok();
    }
    if args.json {
        println!(
            "{}",
            serde_json::to_string_pretty(&serde_json::json!({
                "saved": true,
                "live_patched": live_patched,
                "tun_enabled": policy.tun_enabled,
                "tun_stack": policy.tun_stack,
                "mixed_port": policy.mixed_port,
                "allow_lan": policy.allow_lan,
                "ipv6": policy.ipv6,
                "log_level": policy.log_level,
            }))?
        );
    } else {
        println!(
            "Updated Mihomo core config (tun={}, port={}, allow_lan={}, ipv6={}, live_patched={})",
            policy.tun_enabled, policy.mixed_port, policy.allow_lan, policy.ipv6, live_patched
        );
    }
    Ok(())
}

#[allow(clippy::too_many_lines)]
fn handle_rules(policy_path: &Path, cmd: Command) -> Result<(), Box<dyn std::error::Error>> {
    match cmd {
        Command::ListRules { json } => {
            let policy = load_or_default_policy(policy_path)?;
            if json {
                println!("{}", serde_json::to_string_pretty(&policy.quick_rules)?);
            } else if policy.quick_rules.is_empty() {
                println!("No override rules configured (using active YAML rules directly).");
            } else {
                for r in &policy.quick_rules {
                    let state = if r.enabled { "ON " } else { "OFF" };
                    println!(
                        "[{state}] {:<16} {}",
                        r.id,
                        r.to_mihomo_rule().unwrap_or_default()
                    );
                }
            }
        }
        Command::AddRule(args) => {
            let mut policy = load_or_default_policy(policy_path)?;
            policy.quick_rules.retain(|r| r.id != args.id);
            policy.quick_rules.push(QuickRule {
                id: args.id,
                enabled: true,
                match_type: args.match_type.into(),
                pattern: args.pattern,
                target_policy: args.target,
                comment: args.comment,
            });
            policy.save(policy_path)?;
            println!("saved override rule to {}", policy_path.display());
        }
        Command::ToggleRule { id, enabled } => {
            let mut policy = load_or_default_policy(policy_path)?;
            let rule = policy
                .quick_rules
                .iter_mut()
                .find(|r| r.id == id)
                .ok_or_else(|| format!("rule id '{id}' not found"))?;
            rule.enabled = enabled;
            policy.save(policy_path)?;
            println!("rule '{id}' enabled={enabled}");
        }
        Command::RemoveRule { id } => {
            let mut policy = load_or_default_policy(policy_path)?;
            let before = policy.quick_rules.len();
            policy.quick_rules.retain(|r| r.id != id);
            if policy.quick_rules.len() == before {
                return Err(format!("rule id '{id}' not found").into());
            }
            policy.save(policy_path)?;
            println!("removed rule '{id}' from {}", policy_path.display());
        }
        Command::DirectPresets(args) => {
            let mut policy = load_or_default_policy(policy_path)?;
            let mut dirty = false;
            if let Some(enabled) = args.remote_desktop_p2p {
                policy.direct_presets.remote_desktop_p2p = enabled;
                dirty = true;
            }
            if let Some(ref suf) = args.add_intranet {
                let clean = suf.trim().trim_start_matches('.').to_owned();
                if !clean.is_empty()
                    && !policy
                        .direct_presets
                        .intranet_domain_suffixes
                        .contains(&clean)
                {
                    policy.direct_presets.intranet_domain_suffixes.push(clean);
                    dirty = true;
                }
            }
            if let Some(ref suf) = args.remove_intranet {
                let clean = suf.trim().trim_start_matches('.');
                policy
                    .direct_presets
                    .intranet_domain_suffixes
                    .retain(|s| s != clean);
                dirty = true;
            }
            if let Some(ref proc_name) = args.add_process {
                let clean = proc_name.trim().to_owned();
                if !clean.is_empty() && !policy.direct_presets.direct_process_names.contains(&clean)
                {
                    policy.direct_presets.direct_process_names.push(clean);
                    dirty = true;
                }
            }
            if let Some(ref proc_name) = args.remove_process {
                let clean = proc_name.trim();
                policy
                    .direct_presets
                    .direct_process_names
                    .retain(|s| s != clean);
                dirty = true;
            }
            if dirty {
                policy.save(policy_path)?;
            }
            let expanded = policy.direct_presets.to_mihomo_rules()?;
            if args.json {
                println!(
                    "{}",
                    serde_json::to_string_pretty(&serde_json::json!({
                        "remote_desktop_p2p": policy.direct_presets.remote_desktop_p2p,
                        "intranet_domain_suffixes": policy.direct_presets.intranet_domain_suffixes,
                        "direct_process_names": policy.direct_presets.direct_process_names,
                        "expanded_rules": expanded,
                    }))?
                );
            } else {
                println!(
                    "remote_desktop_p2p={} | intranet={} | custom_processes={} | total_rules={}",
                    policy.direct_presets.remote_desktop_p2p,
                    policy.direct_presets.intranet_domain_suffixes.len(),
                    policy.direct_presets.direct_process_names.len(),
                    expanded.len()
                );
                for r in expanded {
                    println!("  - {r}");
                }
            }
        }
        _ => unreachable!(),
    }
    Ok(())
}

fn handle_chains(policy_path: &Path, cmd: Command) -> Result<(), Box<dyn std::error::Error>> {
    match cmd {
        Command::ListChains { json } => {
            let policy = load_or_default_policy(policy_path)?;
            if json {
                println!("{}", serde_json::to_string_pretty(&policy.chains)?);
            } else if policy.chains.is_empty() {
                println!("No chained proxies configured.");
            } else {
                for c in &policy.chains {
                    println!(
                        "{:<14} {} : {} -> {}://{}:{}",
                        c.id, c.name, c.entry_proxy, c.exit_type, c.exit_server, c.exit_port
                    );
                }
            }
        }
        Command::AddChain(args) => {
            let mut policy = load_or_default_policy(policy_path)?;
            policy.chains.retain(|c| c.id != args.id);
            policy.chains.push(ProxyChain {
                id: args.id,
                name: args.name,
                enabled: true,
                entry_proxy: args.entry,
                exit_type: args.exit_type,
                exit_server: args.server,
                exit_port: args.port,
                exit_username: args.username,
                exit_password: args.password,
                exit_cipher: None,
                exit_tls: args.tls,
                exit_udp: true,
                extra_yaml_lines: Vec::new(),
            });
            policy.save(policy_path)?;
            println!("saved chained proxy to {}", policy_path.display());
        }
        Command::ToggleChain { id, enabled } => {
            let mut policy = load_or_default_policy(policy_path)?;
            let Some(chain) = policy.chains.iter_mut().find(|c| c.id == id) else {
                return Err(format!("chain '{id}' not found").into());
            };
            chain.enabled = enabled;
            policy.save(policy_path)?;
            println!("chain '{id}' enabled={enabled}");
        }
        Command::RemoveChain { id } => {
            let mut policy = load_or_default_policy(policy_path)?;
            let before = policy.chains.len();
            policy.chains.retain(|c| c.id != id);
            if policy.chains.len() == before {
                return Err(format!("chain id '{id}' not found").into());
            }
            policy.save(policy_path)?;
            println!("removed chain '{id}' from {}", policy_path.display());
        }
        _ => unreachable!(),
    }
    Ok(())
}

#[allow(clippy::too_many_lines)]
fn handle_profiles(policy_path: &Path, cmd: Command) -> Result<(), Box<dyn std::error::Error>> {
    match cmd {
        Command::DetectClash { home, json } => {
            let root = home.unwrap_or_else(NukaPaths::home_dir);
            let detected = detect_local_clash_profiles(&root);
            if json {
                println!("{}", serde_json::to_string_pretty(&detected)?);
            } else if detected.is_empty() {
                println!("No local Clash/Mihomo YAML profiles detected.");
            } else {
                for p in &detected {
                    println!(
                        "{:<16} {:<24} groups={:<3} nodes={:<4} protocols={} path={}",
                        p.client,
                        p.file_name,
                        p.group_count,
                        p.node_count,
                        p.protocols.join("/"),
                        p.path.display()
                    );
                }
            }
        }
        Command::ImportYaml {
            path,
            name,
            import_rules,
            json,
        } => {
            let summary =
                import_clash_yaml_file(policy_path, &path, name.as_deref(), import_rules)?;
            if json {
                println!("{}", serde_json::to_string_pretty(&summary)?);
            } else {
                println!(
                    "Imported & activated '{}' -> {} groups, {} nodes, {} rules",
                    summary.profile.name,
                    summary.group_count,
                    summary.imported_nodes,
                    summary.rule_count
                );
            }
        }
        Command::AddSubscription { name, url, json } => {
            let summary = import_clash_subscription_url(policy_path, &name, &url)?;
            if json {
                println!("{}", serde_json::to_string_pretty(&summary)?);
            } else {
                println!(
                    "Subscribed & activated '{}' -> {} groups, {} nodes, {} rules",
                    summary.profile.name,
                    summary.group_count,
                    summary.imported_nodes,
                    summary.rule_count
                );
            }
        }
        Command::UpdateProfile { id, json } => {
            let summary = refresh_subscription_profile(policy_path, &id)?;
            if json {
                println!("{}", serde_json::to_string_pretty(&summary)?);
            } else {
                println!(
                    "Refreshed '{}' -> {} groups, {} nodes, {} rules",
                    summary.profile.name,
                    summary.group_count,
                    summary.imported_nodes,
                    summary.rule_count
                );
            }
        }
        Command::UseProfile { id, json } => {
            let mut policy = load_or_default_policy(policy_path)?;
            if !policy.local_profiles.iter().any(|p| p.id == id) {
                return Err(format!("profile '{id}' not found").into());
            }
            policy.active_profile_id = Some(id.clone());
            policy.save(policy_path)?;
            if json {
                println!(
                    "{}",
                    serde_json::to_string_pretty(&serde_json::json!({
                        "active_profile_id": id
                    }))?
                );
            } else {
                println!("active profile -> {id}");
            }
        }
        Command::ListProfiles { json } => {
            let policy = load_or_default_policy(policy_path)?;
            if json {
                println!(
                    "{}",
                    serde_json::to_string_pretty(&serde_json::json!({
                        "active_profile_id": policy.active_profile_id,
                        "profiles": policy.local_profiles,
                    }))?
                );
            } else if policy.local_profiles.is_empty() {
                println!("No imported Clash YAML profiles.");
            } else {
                let active_id = policy.active_profile().map(|p| p.id.as_str());
                for p in &policy.local_profiles {
                    let star = if active_id == Some(p.id.as_str()) {
                        "*"
                    } else {
                        " "
                    };
                    println!(
                        "{star} {:<18} {:<22} groups={:<3} nodes={:<4} rules={:<4}",
                        p.id, p.name, p.group_count, p.node_count, p.rule_count
                    );
                }
            }
        }
        Command::RemoveProfile { id } => {
            let mut policy = load_or_default_policy(policy_path)?;
            let before = policy.local_profiles.len();
            policy.local_profiles.retain(|p| p.id != id);
            if policy.local_profiles.len() == before {
                return Err(format!("local profile '{id}' not found").into());
            }
            if policy.active_profile_id.as_deref() == Some(id.as_str()) {
                policy.active_profile_id = policy.local_profiles.first().map(|p| p.id.clone());
            }
            policy.save(policy_path)?;
            println!("removed profile '{id}' from {}", policy_path.display());
        }
        Command::ListNodes { json } => {
            let policy = load_or_default_policy(policy_path)?;
            let (_, summaries) = load_nodes_from_policy(&policy, policy_path)?;
            if json {
                println!("{}", serde_json::to_string_pretty(&summaries)?);
            } else if summaries.is_empty() {
                println!(
                    "No nodes loaded. Import a Clash YAML profile with `nuka-proxy import-yaml`."
                );
            } else {
                for n in &summaries {
                    let hop = n
                        .dialer_proxy
                        .as_deref()
                        .map_or(String::new(), |d| format!(" via {d}"));
                    println!("{:<12} {}{hop}", n.proxy_type, n.name);
                }
            }
        }
        _ => unreachable!(),
    }
    Ok(())
}

#[allow(clippy::too_many_lines)]
fn run() -> Result<(), Box<dyn std::error::Error>> {
    let cli = Cli::parse();
    let client = UdsMihomoClient::new(&cli.uds);

    match cli.command {
        Command::Schema => println!("{}", export_json_schema::<ProxyPolicyConfig>()?),
        Command::Validate { json } => handle_validate(&cli.policy, json)?,
        Command::Compile { output } => {
            let policy = load_or_default_policy(&cli.policy)?;
            let yaml = compile_policy_with_profiles(&policy, &cli.policy, &[])?;
            if let Some(dest) = output {
                if let Some(parent) = dest.parent()
                    && !parent.as_os_str().is_empty()
                {
                    std::fs::create_dir_all(parent)?;
                }
                std::fs::write(&dest, yaml)?;
            } else {
                print!("{yaml}");
            }
        }
        Command::Apply(args) => handle_apply(&cli.policy, &args, &client)?,
        Command::Status {
            watch,
            interval_ms,
            json,
        } => handle_status(&cli.policy, &client, &cli.uds, watch, interval_ms, json)?,
        Command::Groups { json } => handle_groups(&cli.policy, &client, json)?,
        Command::TestDelay {
            group,
            url,
            timeout_ms,
            json,
        } => {
            let delays = client.test_group_delay(&group, &url, timeout_ms)?;
            if json {
                println!("{}", serde_json::to_string_pretty(&delays)?);
            } else {
                for (name, ms) in delays {
                    println!("{name:<28} {ms} ms");
                }
            }
        }
        Command::Connections { json } => {
            let snap = client.connections().unwrap_or_default();
            if json {
                println!("{}", serde_json::to_string_pretty(&snap)?);
            } else {
                println!(
                    "Connections: {} | Up: {} B | Down: {} B",
                    snap.connections.len(),
                    snap.upload_total,
                    snap.download_total
                );
            }
        }
        Command::CloseConnections { id } => {
            client.close_connections(id.as_deref())?;
            println!("closed connections");
        }
        Command::LiveRules { json } => {
            let rules = client.rules().unwrap_or_default();
            if json {
                println!("{}", serde_json::to_string_pretty(&rules)?);
            } else {
                for r in rules {
                    println!("{},{},{}", r.rule_type, r.payload, r.proxy);
                }
            }
        }
        Command::CoreConfig(args) => handle_core_config(&cli.policy, &args, &client)?,
        Command::FlushFakeip => {
            client.flush_fakeip()?;
            println!("flushed Fake-IP DNS cache");
        }
        Command::Mode { value, cycle } => {
            let mut policy = load_or_default_policy(&cli.policy)?;
            let target = if cycle {
                let current = client
                    .status()
                    .ok()
                    .and_then(|s| ProxyMode::parse_loose(&s.mode).ok())
                    .unwrap_or(policy.mode);
                current.next()
            } else {
                let raw = value.ok_or("provide mode (rule|global|direct) or --cycle")?;
                ProxyMode::parse_loose(&raw)?
            };
            policy.mode = target;
            // Always update live Mihomo over UDS first (works for any `nuka-proxy` group user)
            let live_ok = client.set_mode(target).is_ok();
            // Persist mode to system policy.toml if writable, plus user fallback marker
            let saved_sys = policy.save(&cli.policy).is_ok();
            write_user_mode_override(target);
            if !live_ok && !saved_sys && !user_mode_override_path().exists() {
                return Err("failed to update Mihomo mode via UDS or persist policy".into());
            }
            println!("mode={}", target.as_str());
        }
        Command::Switch { group, node } => {
            client.select_proxy(&group, &node)?;
            println!("switched {group} -> {node}");
        }
        cmd @ (Command::ListRules { .. }
        | Command::AddRule(_)
        | Command::ToggleRule { .. }
        | Command::RemoveRule { .. }
        | Command::DirectPresets(_)) => handle_rules(&cli.policy, cmd)?,
        cmd @ (Command::ListChains { .. }
        | Command::AddChain(_)
        | Command::ToggleChain { .. }
        | Command::RemoveChain { .. }) => {
            handle_chains(&cli.policy, cmd)?;
        }
        cmd @ (Command::DetectClash { .. }
        | Command::ImportYaml { .. }
        | Command::AddSubscription { .. }
        | Command::UpdateProfile { .. }
        | Command::UseProfile { .. }
        | Command::ListProfiles { .. }
        | Command::RemoveProfile { .. }
        | Command::ListNodes { .. }) => {
            handle_profiles(&cli.policy, cmd)?;
        }
    }
    Ok(())
}

fn main() -> ExitCode {
    tracing_subscriber::fmt()
        .with_writer(std::io::stderr)
        .with_env_filter(
            tracing_subscriber::EnvFilter::try_from_default_env()
                .unwrap_or_else(|_| tracing_subscriber::EnvFilter::new("warn")),
        )
        .init();

    match run() {
        Ok(()) => ExitCode::SUCCESS,
        Err(err) => {
            eprintln!("nuka-proxy error: {err}");
            ExitCode::FAILURE
        }
    }
}
