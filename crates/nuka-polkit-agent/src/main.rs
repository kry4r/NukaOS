use std::collections::BTreeMap;
use std::io::{self, Read};
use std::path::PathBuf;
use std::process::ExitCode;

use clap::{Parser, Subcommand};
use nuka_polkit_agent::{
    AgentConfig, PolkitChallenge, build_approval_ui_request, classify_polkit_tier,
    handle_challenge, probe_status, serve_polkit_agent,
};

#[derive(Debug, Parser)]
#[command(
    name = "nuka-polkit-agent",
    version,
    about = "NukaOS unified Polkit authentication agent routing prompts to nuka-approval-ui"
)]
struct Cli {
    /// Override `nuka-approval-ui` binary path
    #[arg(long, global = true)]
    approval_ui: Option<PathBuf>,

    /// Override `polkit-agent-helper-1` binary path
    #[arg(long, global = true)]
    helper_bin: Option<PathBuf>,

    /// Override primary JSONL audit log path
    #[arg(long, global = true)]
    audit_log: Option<PathBuf>,

    #[command(subcommand)]
    command: Command,
}

#[derive(Debug, Subcommand)]
enum Command {
    /// Register on the Linux system D-Bus and serve Polkit authentication prompts
    Serve {
        /// Explicitly set the logind session ID instead of reading `XDG_SESSION_ID`
        #[arg(long)]
        session_id: Option<String>,
    },
    /// Preview the `nuka-approval-ui` request framing for a Polkit action
    Preview {
        /// Polkit action ID (e.g. `org.freedesktop.policykit.exec`)
        #[arg(long)]
        action: String,
        /// Human-readable authorization message
        #[arg(long)]
        message: String,
        /// Candidate identity (repeatable, e.g. `unix-user:nuka`)
        #[arg(long)]
        identity: Vec<String>,
        /// Extra Polkit detail pair in `key=value` form (repeatable)
        #[arg(long)]
        detail: Vec<String>,
        /// Also launch `nuka-approval-ui` interactively using the generated payload
        #[arg(long)]
        launch: bool,
    },
    /// Inspect agent binaries, `fprintd` presence, D-Bus bridge, and audit paths
    Status {
        #[arg(long)]
        json: bool,
    },
    /// Process a single JSON-encoded `PolkitChallenge` (invoked by the D-Bus bridge)
    HandleChallenge {
        /// Inline JSON challenge payload
        #[arg(long)]
        json: Option<String>,
        /// Read JSON challenge payload from stdin
        #[arg(long)]
        stdin: bool,
        /// Skip calling `polkit-agent-helper-1` (UI + audit dry check)
        #[arg(long)]
        skip_helper: bool,
    },
}

fn build_config(cli: &Cli, session_override: Option<String>) -> AgentConfig {
    let mut cfg = AgentConfig::default();
    if let Some(bin) = &cli.approval_ui {
        cfg.approval_ui_bin.clone_from(bin);
    }
    if let Some(helper) = &cli.helper_bin {
        cfg.helper_bin.clone_from(helper);
    }
    if let Some(audit) = &cli.audit_log {
        cfg.primary_audit_log.clone_from(audit);
    }
    if session_override.is_some() {
        cfg.session_id = session_override;
    }
    cfg
}

fn cmd_preview(
    cli: &Cli,
    action: &str,
    message: &str,
    identity: &[String],
    detail: &[String],
    launch: bool,
) -> Result<ExitCode, Box<dyn std::error::Error>> {
    let mut details = BTreeMap::new();
    for pair in detail {
        if let Some((k, v)) = pair.split_once('=') {
            details.insert(k.trim().to_owned(), v.trim().to_owned());
        }
    }
    let identities = if identity.is_empty() {
        vec![format!(
            "unix-user:{}",
            std::env::var("USER").unwrap_or_else(|_| "nuka".into())
        )]
    } else {
        identity.to_vec()
    };
    let challenge = PolkitChallenge {
        action_id: action.to_owned(),
        message: message.to_owned(),
        cookie: "preview-cookie".into(),
        identities,
        details,
        icon_name: None,
    };
    let tier = classify_polkit_tier(&challenge.action_id);
    let request = build_approval_ui_request(&challenge);

    if launch {
        let cfg = build_config(cli, None);
        let outcome = handle_challenge(&cfg, &challenge, true)?;
        println!("{}", serde_json::to_string_pretty(&outcome)?);
        return Ok(if outcome.approved {
            ExitCode::SUCCESS
        } else {
            ExitCode::FAILURE
        });
    }

    println!(
        "{}",
        serde_json::to_string_pretty(&serde_json::json!({
            "tier": tier,
            "request": request,
        }))?
    );
    Ok(ExitCode::SUCCESS)
}

fn cmd_status(cli: &Cli, json: bool) -> Result<ExitCode, Box<dyn std::error::Error>> {
    let cfg = build_config(cli, None);
    let status = probe_status(&cfg);
    if json {
        println!("{}", serde_json::to_string_pretty(&status)?);
    } else {
        println!(
            "nuka-polkit-agent ({}) — object={}",
            status.platform, status.object_path
        );
        println!(
            "  approval-ui : {} (available={})",
            status.approval_ui_bin, status.approval_ui_available
        );
        println!(
            "  pam helper  : {} (available={})",
            status.polkit_helper_bin, status.polkit_helper_available
        );
        println!("  fprintd     : available={}", status.fprintd_available);
        println!("  dbus bridge : available={}", status.dbus_bridge_available);
        println!("  audit log   : {}", status.primary_audit_log);
        println!("  fallback    : {}", status.fallback_audit_log);
    }
    Ok(ExitCode::SUCCESS)
}

fn cmd_handle_challenge(
    cli: &Cli,
    json: Option<&str>,
    stdin: bool,
    skip_helper: bool,
) -> Result<ExitCode, Box<dyn std::error::Error>> {
    let raw = if let Some(inline) = json {
        inline.to_owned()
    } else if stdin {
        let mut buf = String::new();
        io::stdin().read_to_string(&mut buf)?;
        buf
    } else {
        return Err("either --json <payload> or --stdin must be provided".into());
    };
    let challenge: PolkitChallenge = serde_json::from_str(&raw)?;
    let cfg = build_config(cli, None);
    let outcome = handle_challenge(&cfg, &challenge, skip_helper)?;
    println!("{}", serde_json::to_string(&outcome)?);
    if outcome.approved {
        Ok(ExitCode::SUCCESS)
    } else if outcome.timed_out || outcome.helper_verified.is_none() {
        // Exit code 2 signals explicit user cancellation/timeout to the D-Bus bridge.
        Ok(ExitCode::from(2))
    } else {
        Ok(ExitCode::FAILURE)
    }
}

fn run() -> Result<ExitCode, Box<dyn std::error::Error>> {
    let cli = Cli::parse();
    match &cli.command {
        Command::Serve { session_id } => {
            let cfg = build_config(&cli, session_id.clone());
            serve_polkit_agent(&cfg)?;
            Ok(ExitCode::SUCCESS)
        }
        Command::Preview {
            action,
            message,
            identity,
            detail,
            launch,
        } => cmd_preview(&cli, action, message, identity, detail, *launch),
        Command::Status { json } => cmd_status(&cli, *json),
        Command::HandleChallenge {
            json,
            stdin,
            skip_helper,
        } => cmd_handle_challenge(&cli, json.as_deref(), *stdin, *skip_helper),
    }
}

fn main() -> ExitCode {
    tracing_subscriber::fmt()
        .with_writer(io::stderr)
        .with_env_filter(
            tracing_subscriber::EnvFilter::try_from_default_env()
                .unwrap_or_else(|_| tracing_subscriber::EnvFilter::new("warn")),
        )
        .init();

    match run() {
        Ok(code) => code,
        Err(err) => {
            eprintln!("nuka-polkit-agent error: {err}");
            ExitCode::FAILURE
        }
    }
}
