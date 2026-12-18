use std::path::{Path, PathBuf};
use std::process::ExitCode;
use std::thread;
use std::time::Duration;

use clap::{Parser, Subcommand, ValueEnum};
use nuka_core::{NukaPaths, export_json_schema};
use nuka_proxy::model::{DEFAULT_RUNTIME_YAML, DEFAULT_UDS_PATH, DEFAULT_WORK_DIR};
use nuka_proxy::{
    HarnessProxyRoute, MatchType, MihomoCliChecker, MihomoClient, ProxyChain, ProxyMode,
    ProxyPolicyConfig, ProxyStatusSnapshot, QuickRule, UdsMihomoClient,
    apply_runtime_transactional, compile_policy_with_profiles, detect_local_clash_profiles,
    import_clash_yaml_file, load_nodes_from_policy,
};

#[derive(Debug, Parser)]
#[command(
    name = "nuka-proxy",
    version,
    about = "NukaOS Mihomo proxy compiler, custom & AI-harness router, and UDS controller"
)]
struct Cli {
    /// Path to declarative policy TOML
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
struct AddHarnessArgs {
    #[arg(long)]
    id: String,
    #[arg(long)]
    label: String,
    #[arg(long)]
    group: String,
    #[arg(long = "domain")]
    domains: Vec<String>,
    #[arg(long = "keyword")]
    keywords: Vec<String>,
    #[arg(long = "process")]
    processes: Vec<String>,
    #[arg(long)]
    node: Option<String>,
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
    #[arg(long = "bind-harness")]
    bind_harnesses: Vec<String>,
}

#[derive(Debug, Subcommand)]
enum Command {
    /// Validate declarative policy.toml syntax and rule invariants
    Validate {
        #[arg(long)]
        json: bool,
    },
    /// Compile policy.toml into Mihomo runtime.yaml (stdout or file)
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
    /// Set or cycle routing mode (`rule`, `global`, `direct`, or `--cycle`)
    Mode {
        value: Option<String>,
        #[arg(long)]
        cycle: bool,
    },
    /// Switch active outbound node in any Mihomo proxy group (e.g. `AI-Claude`, `PROXY`)
    Switch { group: String, node: String },
    /// List configured custom rules
    ListRules {
        #[arg(long)]
        json: bool,
    },
    /// Append or update a high-priority custom rule in policy.toml
    AddRule(AddRuleArgs),
    /// Enable or disable a custom rule by ID
    ToggleRule {
        id: String,
        #[arg(long)]
        enabled: bool,
    },
    /// Remove a custom rule by ID from policy.toml
    RemoveRule { id: String },
    /// List AI Harness proxy routing groups and pinned nodes
    ListHarnesses {
        #[arg(long)]
        json: bool,
    },
    /// Add or update a custom AI Harness routing group with domains/processes
    AddHarness(AddHarnessArgs),
    /// Pin a proxy node for a specific AI Harness (persists policy and optionally switches live)
    SetHarnessNode {
        harness_id: String,
        node: String,
        #[arg(long)]
        live: bool,
    },
    /// List configured multi-hop chained proxies (`dialer-proxy`)
    ListChains {
        #[arg(long)]
        json: bool,
    },
    /// Add or update a chained proxy (`entry` hop -> clean `exit` server)
    AddChain(AddChainArgs),
    /// Remove a chained proxy by ID
    RemoveChain { id: String },
    /// Auto-detect local Clash / Clash Verge / Mihomo YAML profiles on this machine
    DetectClash {
        #[arg(long)]
        home: Option<PathBuf>,
        #[arg(long)]
        json: bool,
    },
    /// Import a local Clash / Mihomo YAML file into NukaOS proxy policy (lossless protocol copy)
    ImportYaml {
        path: PathBuf,
        #[arg(long)]
        name: Option<String>,
        #[arg(long)]
        import_rules: bool,
        #[arg(long)]
        json: bool,
    },
    /// List imported local Clash YAML profiles
    ListProfiles {
        #[arg(long)]
        json: bool,
    },
    /// Remove an imported local Clash YAML profile by ID
    RemoveProfile { id: String },
    /// List all compiled outbound nodes from imported YAML profiles and proxy chains
    ListNodes {
        #[arg(long)]
        json: bool,
    },
    /// Export JSON Schema for `ProxyPolicyConfig`
    Schema,
}

fn load_or_default_policy(path: &Path) -> Result<ProxyPolicyConfig, Box<dyn std::error::Error>> {
    if path.exists() {
        Ok(ProxyPolicyConfig::load(path)?)
    } else {
        Ok(ProxyPolicyConfig::default())
    }
}

fn handle_status(
    client: &UdsMihomoClient,
    uds_path: &Path,
    watch: bool,
    interval_ms: u64,
    json: bool,
) -> Result<(), Box<dyn std::error::Error>> {
    let emit = || -> Result<(), Box<dyn std::error::Error>> {
        let snap = client
            .status()
            .unwrap_or_else(|_| ProxyStatusSnapshot::offline());
        if json {
            println!("{}", serde_json::to_string(&snap)?);
        } else if snap.connected {
            println!(
                "Mihomo {} | mode={} | node={} | delay={}ms",
                snap.version, snap.mode, snap.active_node, snap.latency_ms
            );
        } else {
            println!("Mihomo Offline (socket: {})", uds_path.display());
        }
        Ok(())
    };

    if watch {
        let wait = Duration::from_millis(interval_ms.max(250));
        loop {
            emit()?;
            thread::sleep(wait);
        }
    }
    emit()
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
    if json {
        println!(
            "{}",
            serde_json::to_string_pretty(&serde_json::json!({
                "valid": true,
                "mode": policy.mode,
                "tun_enabled": policy.tun_enabled,
                "local_profiles": policy.local_profiles.len(),
                "nodes": nodes.len(),
                "harness_routes": policy.harness_routes.len(),
                "quick_rules": policy.quick_rules.len(),
                "yaml_bytes": yaml.len(),
            }))?
        );
    } else {
        println!(
            "[PASS] policy valid (mode={}, tun={}, profiles={}, nodes={}, harnesses={}, custom_rules={}, compiled={} bytes)",
            policy.mode.as_str(),
            policy.tun_enabled,
            policy.local_profiles.len(),
            nodes.len(),
            policy.harness_routes.len(),
            policy.quick_rules.len(),
            yaml.len()
        );
    }
    Ok(())
}

fn handle_harnesses(
    policy_path: &Path,
    cmd: Command,
    client: &UdsMihomoClient,
) -> Result<(), Box<dyn std::error::Error>> {
    match cmd {
        Command::ListHarnesses { json } => {
            let policy = load_or_default_policy(policy_path)?;
            if json {
                println!("{}", serde_json::to_string_pretty(&policy.harness_routes)?);
            } else {
                for h in &policy.harness_routes {
                    let node = h.preferred_node.as_deref().unwrap_or("PROXY (default)");
                    println!(
                        "{:<10} {:<14} node={:<16} domains={}",
                        h.id,
                        h.group_name,
                        node,
                        h.domains.len()
                    );
                }
            }
        }
        Command::AddHarness(args) => {
            let mut policy = load_or_default_policy(policy_path)?;
            policy.harness_routes.retain(|h| h.id != args.id);
            policy.harness_routes.push(HarnessProxyRoute {
                id: args.id,
                label: args.label,
                group_name: args.group,
                enabled: true,
                preferred_node: args.node,
                domains: args.domains,
                domain_keywords: args.keywords,
                process_names: args.processes,
            });
            policy.save(policy_path)?;
            println!("saved harness route to {}", policy_path.display());
        }
        Command::SetHarnessNode {
            harness_id,
            node,
            live,
        } => {
            let mut policy = load_or_default_policy(policy_path)?;
            let route = policy
                .harness_routes
                .iter_mut()
                .find(|h| h.id == harness_id || h.group_name == harness_id)
                .ok_or_else(|| format!("harness route '{harness_id}' not found"))?;
            let group = route.group_name.clone();
            route.preferred_node = Some(node.clone());
            policy.save(policy_path)?;
            if live {
                client.select_proxy(&group, &node)?;
            }
            println!("harness {group} -> {node}");
        }
        _ => unreachable!(),
    }
    Ok(())
}

fn handle_rules(policy_path: &Path, cmd: Command) -> Result<(), Box<dyn std::error::Error>> {
    match cmd {
        Command::ListRules { json } => {
            let policy = load_or_default_policy(policy_path)?;
            if json {
                println!("{}", serde_json::to_string_pretty(&policy.quick_rules)?);
            } else if policy.quick_rules.is_empty() {
                println!("No custom rules configured.");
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
            println!("saved rule to {}", policy_path.display());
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
                        "{:<14} {} : {} -> {}://{}:{} (bind={:?})",
                        c.id,
                        c.name,
                        c.entry_proxy,
                        c.exit_type,
                        c.exit_server,
                        c.exit_port,
                        c.bind_harnesses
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
                bind_harnesses: args.bind_harnesses,
            });
            policy.save(policy_path)?;
            println!("saved chained proxy to {}", policy_path.display());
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
                        "{:<16} {:<24} nodes={:<4} protocols={} path={}",
                        p.client,
                        p.file_name,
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
                    "Imported '{}' -> {} nodes ({} ad filtered, {} chains, {} rules) into {}",
                    summary.profile.name,
                    summary.imported_nodes,
                    summary.skipped_ad_nodes,
                    summary.dialer_proxy_count,
                    summary.imported_rules,
                    policy_path.display()
                );
            }
        }
        Command::ListProfiles { json } => {
            let policy = load_or_default_policy(policy_path)?;
            if json {
                println!("{}", serde_json::to_string_pretty(&policy.local_profiles)?);
            } else if policy.local_profiles.is_empty() {
                println!("No imported Clash YAML profiles.");
            } else {
                for p in &policy.local_profiles {
                    println!(
                        "{:<18} {:<22} nodes={:<4} protocols={}",
                        p.id,
                        p.name,
                        p.node_count,
                        p.protocols.join("/")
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
                if let Some(parent) = dest.parent() {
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
        } => handle_status(&client, &cli.uds, watch, interval_ms, json)?,
        Command::Mode { value, cycle } => {
            let target = if cycle {
                let current = client
                    .status()
                    .ok()
                    .and_then(|s| ProxyMode::parse_loose(&s.mode).ok())
                    .unwrap_or(ProxyMode::Rule);
                current.next()
            } else {
                let raw = value.ok_or("provide mode (rule|global|direct) or --cycle")?;
                ProxyMode::parse_loose(&raw)?
            };
            client.set_mode(target)?;
            println!("mode={}", target.as_str());
        }
        Command::Switch { group, node } => {
            client.select_proxy(&group, &node)?;
            println!("switched {group} -> {node}");
        }
        cmd @ (Command::ListRules { .. }
        | Command::AddRule(_)
        | Command::ToggleRule { .. }
        | Command::RemoveRule { .. }) => handle_rules(&cli.policy, cmd)?,
        cmd @ (Command::ListHarnesses { .. }
        | Command::AddHarness(_)
        | Command::SetHarnessNode { .. }) => handle_harnesses(&cli.policy, cmd, &client)?,
        cmd @ (Command::ListChains { .. } | Command::AddChain(_) | Command::RemoveChain { .. }) => {
            handle_chains(&cli.policy, cmd)?;
        }
        cmd @ (Command::DetectClash { .. }
        | Command::ImportYaml { .. }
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
