use std::path::PathBuf;
use std::process::ExitCode;

use clap::{Parser, Subcommand, ValueEnum};
use nuka_guardd::{
    GuardAction, GuardConfig, LinuxGuardBackend, ServiceOp, classify_action, execute_transaction,
    serve_system_dbus, validate_action,
};

#[derive(Debug, Parser)]
#[command(
    name = "nuka-guardd",
    version,
    about = "NukaOS single-audit-surface privileged guard daemon & transaction executor"
)]
struct Cli {
    #[arg(long, global = true, default_value = "cli:local")]
    actor: String,

    #[arg(long, global = true)]
    dry_run: bool,

    #[command(subcommand)]
    command: Command,
}

#[derive(Debug, Clone, Copy, ValueEnum)]
enum CliServiceOp {
    Start,
    Stop,
    Restart,
    Reload,
    Status,
}

impl From<CliServiceOp> for ServiceOp {
    fn from(value: CliServiceOp) -> Self {
        match value {
            CliServiceOp::Start => Self::Start,
            CliServiceOp::Stop => Self::Stop,
            CliServiceOp::Restart => Self::Restart,
            CliServiceOp::Reload => Self::Reload,
            CliServiceOp::Status => Self::Status,
        }
    }
}

#[derive(Debug, Subcommand)]
enum Command {
    /// Run resident System D-Bus daemon claiming `org.nukaos.Guard1`
    Serve,
    /// Validate a JSON-encoded `GuardAction` against policy guardrails without executing
    Check { action_json: String },
    /// Create a tagged Snapper snapshot and sync Limine boot entries
    Snapshot { reason: String },
    /// Control a whitelisted systemd unit (`nuka-*`, `NetworkManager`, `bluetooth`, `sddm`, ...)
    Service { unit: String, op: CliServiceOp },
    /// Install packages with mandatory pre-snapshot guard
    PkgInstall { packages: Vec<String> },
    /// Remove non-protected packages with mandatory pre-snapshot guard
    PkgRemove { packages: Vec<String> },
    /// Execute a snapshot-guarded full system upgrade (`pacman -Syu`)
    SystemUpdate,
    /// Preflight and atomically apply a staged Mihomo runtime.yaml
    ApplyProxy { staging_yaml: PathBuf },
    /// Validate and atomically sync staged SDDM theme polarity override
    SyncTheme { bundle_dir: PathBuf },
}

fn run() -> Result<(), Box<dyn std::error::Error>> {
    let cli = Cli::parse();
    let cfg = GuardConfig::default();
    let backend = LinuxGuardBackend;

    let action = match cli.command {
        Command::Serve => {
            serve_system_dbus(cfg)?;
            return Ok(());
        }
        Command::Check { action_json } => {
            let parsed: GuardAction = serde_json::from_str(&action_json)?;
            validate_action(&parsed)?;
            println!(
                "{}",
                serde_json::to_string_pretty(&serde_json::json!({
                    "allowed": true,
                    "action": parsed.action_name(),
                    "polkit_action_id": parsed.polkit_action_id(),
                    "risk_tier": classify_action(&parsed),
                    "requires_pre_snapshot": parsed.requires_pre_snapshot(),
                    "summary": parsed.summary(),
                }))?
            );
            return Ok(());
        }
        Command::Snapshot { reason } => GuardAction::SnapshotCreate { reason },
        Command::Service { unit, op } => GuardAction::ServiceAction {
            unit,
            op: op.into(),
        },
        Command::PkgInstall { packages } => GuardAction::PkgInstall { packages },
        Command::PkgRemove { packages } => GuardAction::PkgRemove { packages },
        Command::SystemUpdate => GuardAction::SystemUpdate,
        Command::ApplyProxy { staging_yaml } => GuardAction::ApplyProxyRuntime { staging_yaml },
        Command::SyncTheme { bundle_dir } => GuardAction::SyncSystemTheme { bundle_dir },
    };

    let caller_uid = std::env::var("PKEXEC_UID")
        .or_else(|_| std::env::var("SUDO_UID"))
        .ok()
        .and_then(|v| v.trim().parse::<u32>().ok())
        .unwrap_or(0);
    let outcome =
        execute_transaction(&cfg, &backend, &cli.actor, caller_uid, &action, cli.dry_run)?;
    println!("{}", serde_json::to_string_pretty(&outcome)?);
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
            eprintln!("nuka-guardd error: {err}");
            ExitCode::FAILURE
        }
    }
}
