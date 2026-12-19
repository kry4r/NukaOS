use std::collections::BTreeMap;
use std::path::PathBuf;
use std::process::ExitCode;

use clap::{Parser, Subcommand};
use nuka_ai_hub::{
    AuthState, HarnessKind, HarnessProfile, PricingCatalog, ProfileStore, collect_usage,
    scan_harnesses, scan_installed_harnesses, switch_profile,
};
use nuka_core::NukaPaths;

#[derive(Debug, Parser)]
#[command(
    name = "nuka-ai-hub",
    version,
    about = "NukaOS native AI Harness discovery, token/cost monitor, and profile switcher"
)]
struct Cli {
    /// Override home directory (defaults to current user's `$HOME`)
    #[arg(long, global = true)]
    home: Option<PathBuf>,

    #[command(subcommand)]
    command: Command,
}

#[derive(Debug, clap::Args)]
struct SaveProfileArgs {
    #[arg(long)]
    harness: String,
    #[arg(long)]
    id: String,
    #[arg(long)]
    label: String,
    #[arg(long)]
    account_login: bool,
    #[arg(long)]
    base_url: Option<String>,
    #[arg(long)]
    api_key: Option<String>,
    #[arg(long)]
    model: Option<String>,
    #[arg(long)]
    proxy_node: Option<String>,
}

#[derive(Debug, Subcommand)]
enum Command {
    /// One-click scan of installed AI harnesses and OAuth / API-key login states
    Scan {
        #[arg(long)]
        installed_only: bool,
        #[arg(long)]
        json: bool,
    },
    /// Aggregate local session token usage and USD/CNY cost (zero-proxy local log parser)
    Usage {
        #[arg(long, default_value_t = 7)]
        days: u32,
        #[arg(long)]
        json: bool,
    },
    /// List saved configuration profiles
    Profiles {
        #[arg(long)]
        json: bool,
    },
    /// Save or update a named harness configuration profile
    SaveProfile(SaveProfileArgs),
    /// Delete a saved configuration profile
    DeleteProfile { harness: String, profile_id: String },
    /// Switch an AI harness to a saved configuration profile
    Switch { harness: String, profile_id: String },
}

fn handle_scan(
    home: &std::path::Path,
    installed_only: bool,
    json: bool,
) -> Result<(), Box<dyn std::error::Error>> {
    let reports = if installed_only {
        scan_installed_harnesses(home)
    } else {
        scan_harnesses(home)
    };
    if json {
        println!("{}", serde_json::to_string_pretty(&reports)?);
        return Ok(());
    }
    for r in &reports {
        let status = if r.installed {
            match &r.auth {
                AuthState::AccountLoggedIn { email, plan, .. } => format!(
                    "Logged In ({}{})",
                    plan.as_deref().unwrap_or("Account"),
                    email
                        .as_deref()
                        .map_or(String::new(), |e| format!(" · {e}"))
                ),
                AuthState::ApiKey { base_url, .. } => {
                    format!("API Key ({})", base_url.as_deref().unwrap_or("Official"))
                }
                AuthState::NotAuthenticated => "Not Logged In".to_owned(),
            }
        } else {
            "Not Installed".to_owned()
        };
        println!(
            "{:<14} {:<12} {:<36} proxy={}",
            r.label, r.id, status, r.proxy_group
        );
    }
    Ok(())
}

fn handle_usage(
    home: &std::path::Path,
    pricing_override: &std::path::Path,
    days: u32,
    json: bool,
) -> Result<(), Box<dyn std::error::Error>> {
    let catalog = PricingCatalog::load_with_override(Some(pricing_override));
    let report = collect_usage(home, &catalog, days);
    if json {
        println!("{}", serde_json::to_string_pretty(&report)?);
        return Ok(());
    }
    println!(
        "Last {}d Total: {} tokens | ${:.4} (¥{:.2})",
        report.window_days,
        report.total_tokens.total_tokens(),
        report.total_cost_usd,
        report.total_cost_cny
    );
    for h in &report.harnesses {
        if h.tokens.requests > 0 {
            println!(
                "  - {:<14} {:>10} tok | ${:.4} | {} reqs",
                h.label,
                h.tokens.total_tokens(),
                h.cost_usd,
                h.tokens.requests
            );
        }
    }
    Ok(())
}

#[allow(clippy::too_many_lines)]
fn run() -> Result<(), Box<dyn std::error::Error>> {
    let cli = Cli::parse();
    let home = cli.home.unwrap_or_else(NukaPaths::home_dir);
    let store_path = home.join(".config/nuka/ai-profiles.toml");
    let pricing_override = home.join(".config/nuka/model-pricing.toml");

    match cli.command {
        Command::Scan {
            installed_only,
            json,
        } => handle_scan(&home, installed_only, json)?,
        Command::Usage { days, json } => handle_usage(&home, &pricing_override, days, json)?,
        Command::Profiles { json } => {
            let store = ProfileStore::load(&store_path)?;
            if json {
                println!("{}", serde_json::to_string_pretty(&store)?);
            } else if store.profiles.is_empty() {
                println!("No saved AI harness profiles.");
            } else {
                for p in &store.profiles {
                    let active = store
                        .active_profiles
                        .get(p.harness.id())
                        .map(String::as_str)
                        == Some(p.id.as_str());
                    let mark = if active { "*" } else { " " };
                    println!(
                        "{mark} {:<10} {:<18} {} (model={})",
                        p.harness.id(),
                        p.id,
                        p.label,
                        p.model.as_deref().unwrap_or("default")
                    );
                }
            }
        }
        Command::SaveProfile(args) => {
            let kind = HarnessKind::parse_id(&args.harness)
                .ok_or_else(|| format!("unknown harness '{}'", args.harness))?;
            let mut store = ProfileStore::load(&store_path)?;
            store.upsert(HarnessProfile {
                id: args.id,
                label: args.label,
                harness: kind,
                use_account_login: args.account_login,
                base_url: args.base_url,
                api_key: args.api_key,
                model: args.model,
                proxy_node: args.proxy_node,
                extra_env: BTreeMap::new(),
            });
            store.save(&store_path)?;
            println!("saved profile to {}", store_path.display());
        }
        Command::DeleteProfile {
            harness,
            profile_id,
        } => {
            let kind = HarnessKind::parse_id(&harness)
                .ok_or_else(|| format!("unknown harness '{harness}'"))?;
            let mut store = ProfileStore::load(&store_path)?;
            let before = store.profiles.len();
            store
                .profiles
                .retain(|p| !(p.harness == kind && p.id == profile_id));
            if store.profiles.len() == before {
                return Err(format!("profile '{profile_id}' not found for {harness}").into());
            }
            if store.active_profiles.get(kind.id()).map(String::as_str) == Some(profile_id.as_str())
            {
                if let Some(next) = store.profiles.iter().find(|p| p.harness == kind) {
                    store
                        .active_profiles
                        .insert(kind.id().to_owned(), next.id.clone());
                } else {
                    store.active_profiles.remove(kind.id());
                }
            }
            store.save(&store_path)?;
            println!(
                "deleted profile '{profile_id}' from {}",
                store_path.display()
            );
        }
        Command::Switch {
            harness,
            profile_id,
        } => {
            let kind = HarnessKind::parse_id(&harness)
                .ok_or_else(|| format!("unknown harness '{harness}'"))?;
            let mut store = ProfileStore::load(&store_path)?;
            let profile = store
                .find(kind, &profile_id)
                .cloned()
                .ok_or_else(|| format!("profile '{profile_id}' not found for {harness}"))?;
            let target_file = switch_profile(&home, &profile)?;
            store
                .active_profiles
                .insert(kind.id().to_owned(), profile.id.clone());
            store.save(&store_path)?;
            println!(
                "switched {} -> {} ({target_file})",
                kind.label(),
                profile.label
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
            eprintln!("nuka-ai-hub error: {err}");
            ExitCode::FAILURE
        }
    }
}
