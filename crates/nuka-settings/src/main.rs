use std::path::PathBuf;
use std::process::ExitCode;

use clap::{Parser, Subcommand};
use nuka_core::NukaPaths;
use nuka_proxy::model::DEFAULT_UDS_PATH;
use nuka_settings::{AiHarnessesService, ProxySettingsService, all_modules, search_modules};
use nuka_ui::NukaTheme;

#[derive(Debug, Parser)]
#[command(
    name = "nuka-settings",
    version,
    about = "NukaOS native System Settings backend (Proxy, AI Harnesses, Appearance, System)"
)]
struct Cli {
    #[arg(long, global = true)]
    home: Option<PathBuf>,

    #[arg(long, global = true, default_value = "/etc/nuka/proxy/policy.toml")]
    policy: PathBuf,

    #[arg(long, global = true, default_value = DEFAULT_UDS_PATH)]
    uds: PathBuf,

    #[command(subcommand)]
    command: Command,
}

#[derive(Debug, Subcommand)]
enum Command {
    /// List or search Settings navigation modules
    Modules {
        #[arg(long)]
        query: Option<String>,
        #[arg(long)]
        json: bool,
    },
    /// Emit unified JSON snapshot for `Network & Proxy` + `AI Harnesses` + active `NukaTheme`
    Snapshot {
        #[arg(long, default_value_t = 7)]
        days: u32,
    },
}

fn run() -> Result<(), Box<dyn std::error::Error>> {
    let cli = Cli::parse();
    let home = cli.home.unwrap_or_else(NukaPaths::home_dir);
    let proxy_svc = ProxySettingsService::new(&cli.policy, &cli.uds);
    let ai_svc = AiHarnessesService::new(&home, proxy_svc.clone());

    match cli.command {
        Command::Modules { query, json } => {
            let list = query
                .as_deref()
                .map_or_else(|| all_modules().iter().collect(), search_modules);
            if json {
                println!("{}", serde_json::to_string_pretty(&list)?);
            } else {
                for m in list {
                    println!("{:<14} {} ({})", m.id, m.title, m.title_zh);
                }
            }
        }
        Command::Snapshot { days } => {
            let theme = NukaTheme::load_from(&home.join(".config/nuka/gpui-theme.json"))
                .unwrap_or_else(|_| NukaTheme::obsidian_dark());
            let proxy = proxy_svc.snapshot()?;
            let ai = ai_svc.scan_and_summarize(days)?;
            println!(
                "{}",
                serde_json::to_string_pretty(&serde_json::json!({
                    "theme": theme,
                    "proxy": proxy,
                    "ai_harnesses": ai,
                }))?
            );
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
            eprintln!("nuka-settings error: {err}");
            ExitCode::FAILURE
        }
    }
}
