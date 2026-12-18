use std::io;
use std::path::{Path, PathBuf};
use std::process::ExitCode;

use clap::{Parser, Subcommand};
use nuka_core::NukaPaths;
use nuka_sync::{
    GitSyncConfig, default_sync_repo_dir, export_bundle_with_options, import_bundle,
    init_sync_repo, inspect_status, pull_sync_repo, push_sync_repo,
};

#[derive(Debug, Parser)]
#[command(
    name = "nuka-sync",
    version,
    about = "NukaOS cross-machine portable workstation config sync with strict secret-leak guard"
)]
struct Cli {
    /// Override target home directory (defaults to `$HOME`)
    #[arg(long, global = true)]
    home: Option<PathBuf>,

    /// Override local sync Git repo directory (defaults to `~/.local/share/nuka/sync-repo`)
    #[arg(long, global = true)]
    repo: Option<PathBuf>,

    #[command(subcommand)]
    command: Command,
}

#[derive(Debug, Subcommand)]
enum Command {
    /// Inspect tracked config files, SHA-256 checksums, and secret-leak status
    Status {
        #[arg(long)]
        json: bool,
    },
    /// Export tracked configs into a versioned portable JSON bundle
    Export {
        /// Output bundle file path
        path: PathBuf,
        /// Redact detected secrets instead of aborting export
        #[arg(long)]
        sanitize: bool,
        #[arg(long)]
        json: bool,
    },
    /// Import a portable JSON bundle into `$HOME` with pre-import backup
    Import {
        /// Input bundle file path
        path: PathBuf,
        /// Preview changes without creating backups or mutating files
        #[arg(long)]
        dry_run: bool,
        #[arg(long)]
        json: bool,
    },
    /// Initialize `~/.local/share/nuka/sync-repo` linked to a Git remote
    Init {
        /// Git remote URL (SSH or HTTPS without embedded credentials)
        remote: String,
        #[arg(long)]
        json: bool,
    },
    /// Export tracked configs into the sync repo, check for secrets, commit, and push
    Push {
        /// Optional Git commit message
        #[arg(short, long)]
        message: Option<String>,
        #[arg(long)]
        json: bool,
    },
    /// Pull latest changes from the sync repo and apply via backup-guarded import
    Pull {
        /// Preview changes without creating backups, mutating `$HOME`, or running reload hooks
        #[arg(long)]
        dry_run: bool,
        /// Skip post-pull `nuka-theme apply` and `hyprctl reload` hooks
        #[arg(long)]
        no_apply: bool,
        #[arg(long)]
        json: bool,
    },
}

fn resolve_home(cli: &Cli) -> PathBuf {
    cli.home.clone().unwrap_or_else(NukaPaths::home_dir)
}

fn resolve_repo(cli: &Cli, home: &Path) -> PathBuf {
    cli.repo
        .clone()
        .unwrap_or_else(|| default_sync_repo_dir(home))
}

fn cmd_status(home: &Path, repo: &Path, json: bool) -> Result<(), Box<dyn std::error::Error>> {
    let report = inspect_status(home, repo)?;
    if json {
        println!("{}", serde_json::to_string_pretty(&report)?);
    } else {
        println!(
            "nuka-sync: {}/{} tracked files present (repo initialized={}, secret findings={})",
            report.present_count,
            report.total_tracked,
            report.sync_repo_initialized,
            report.total_secret_findings
        );
        for f in &report.files {
            if f.present {
                let short_sha = f.sha256.as_deref().map_or("-", |s| &s[..12]);
                println!(
                    "  [present] {}  sha256={short_sha}  secrets={}",
                    f.rel_path, f.secret_findings
                );
            } else {
                println!("  [missing] {}", f.rel_path);
            }
        }
    }
    Ok(())
}

fn cmd_export(
    home: &Path,
    path: &Path,
    sanitize: bool,
    json: bool,
) -> Result<(), Box<dyn std::error::Error>> {
    let bundle = export_bundle_with_options(home, path, sanitize)?;
    if json {
        println!(
            "{}",
            serde_json::to_string_pretty(&serde_json::json!({
                "path": path,
                "schema_version": bundle.schema_version,
                "exported_at": bundle.exported_at,
                "hostname": bundle.hostname,
                "entries": bundle.entries.len(),
                "sanitized": sanitize,
            }))?
        );
    } else {
        println!(
            "Exported {} file(s) to {} (schema v{})",
            bundle.entries.len(),
            path.display(),
            bundle.schema_version
        );
    }
    Ok(())
}

fn cmd_import(
    home: &Path,
    path: &Path,
    dry_run: bool,
    json: bool,
) -> Result<(), Box<dyn std::error::Error>> {
    let outcome = import_bundle(home, path, dry_run)?;
    if json {
        println!("{}", serde_json::to_string_pretty(&outcome)?);
    } else {
        let prefix = if outcome.dry_run { "[dry-run] " } else { "" };
        println!(
            "{prefix}Import from {} (schema v{}): {} written, {} unchanged, {} backed up",
            outcome.source_hostname,
            outcome.schema_version,
            outcome.written_files.len(),
            outcome.unchanged_files.len(),
            outcome.backed_up_files.len()
        );
        if let Some(dir) = &outcome.backup_dir {
            println!("  backup: {}", dir.display());
        }
    }
    Ok(())
}

fn cmd_pull(
    home: PathBuf,
    repo: PathBuf,
    dry_run: bool,
    no_apply: bool,
    json: bool,
) -> Result<(), Box<dyn std::error::Error>> {
    let cfg = GitSyncConfig {
        home_dir: home,
        repo_dir: repo,
        apply_hooks: !no_apply,
    };
    let outcome = pull_sync_repo(&cfg, dry_run)?;
    if json {
        println!("{}", serde_json::to_string_pretty(&outcome)?);
    } else {
        let prefix = if outcome.import.dry_run {
            "[dry-run] "
        } else {
            ""
        };
        println!(
            "{prefix}Pulled repo {} -> {} written, {} unchanged, hooks={:?}",
            outcome.repo_dir.display(),
            outcome.import.written_files.len(),
            outcome.import.unchanged_files.len(),
            outcome.hooks_triggered
        );
        if let Some(dir) = &outcome.import.backup_dir {
            println!("  backup: {}", dir.display());
        }
    }
    Ok(())
}

fn run() -> Result<(), Box<dyn std::error::Error>> {
    let cli = Cli::parse();
    let home = resolve_home(&cli);
    let repo = resolve_repo(&cli, &home);

    match &cli.command {
        Command::Status { json } => cmd_status(&home, &repo, *json)?,
        Command::Export {
            path,
            sanitize,
            json,
        } => cmd_export(&home, path, *sanitize, *json)?,
        Command::Import {
            path,
            dry_run,
            json,
        } => cmd_import(&home, path, *dry_run, *json)?,
        Command::Init { remote, json } => {
            let outcome = init_sync_repo(&repo, remote)?;
            if *json {
                println!("{}", serde_json::to_string_pretty(&outcome)?);
            } else {
                println!(
                    "Initialized sync repo at {} -> {}",
                    outcome.repo_dir.display(),
                    outcome.remote_url
                );
            }
        }
        Command::Push { message, json } => {
            let cfg = GitSyncConfig {
                home_dir: home,
                repo_dir: repo,
                apply_hooks: false,
            };
            let outcome = push_sync_repo(&cfg, message.as_deref())?;
            if *json {
                println!("{}", serde_json::to_string_pretty(&outcome)?);
            } else {
                println!(
                    "Pushed {} file(s) from {} (committed={}, pushed={})",
                    outcome.exported_files,
                    outcome.repo_dir.display(),
                    outcome.committed,
                    outcome.pushed
                );
            }
        }
        Command::Pull {
            dry_run,
            no_apply,
            json,
        } => cmd_pull(home, repo, *dry_run, *no_apply, *json)?,
    }
    Ok(())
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
        Ok(()) => ExitCode::SUCCESS,
        Err(err) => {
            eprintln!("nuka-sync error: {err}");
            ExitCode::FAILURE
        }
    }
}
