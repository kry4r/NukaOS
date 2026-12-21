use std::collections::BTreeMap;
use std::io;
use std::path::PathBuf;
use std::process::ExitCode;

use clap::{Parser, Subcommand};
use nuka_heald::{
    DEFAULT_DEDUP_WINDOW_SECS, IncidentSeverity, IncidentSource, IncidentStore, RawIncidentEvent,
    parse_coredump_event, parse_pacman_hook_event,
};

#[derive(Debug, Parser)]
#[command(
    name = "nuka-heald",
    version,
    about = "NukaOS system self-healing incident watcher & sanitized diagnostic store"
)]
struct Cli {
    /// Override incidents directory (default: ~/.local/state/nuka/incidents)
    #[arg(long, global = true)]
    incidents_dir: Option<PathBuf>,

    #[command(subcommand)]
    command: Command,
}

#[derive(Debug, Subcommand)]
enum Command {
    /// Watch journalctl error/emergency stream and notify with an 'Ask AI' action (Linux)
    Watch {
        #[arg(long, default_value_t = DEFAULT_DEDUP_WINDOW_SECS)]
        dedup_secs: u64,
    },
    /// Ingest a single incident event from CLI, ALPM hook, or coredump helper
    Ingest {
        #[arg(long)]
        unit: String,
        #[arg(long)]
        message: String,
        #[arg(long, value_enum, default_value_t = IncidentSource::Journal)]
        source: IncidentSource,
        #[arg(long, default_value_t = 3)]
        priority: u8,
        #[arg(long)]
        json: bool,
    },
    /// List open (or all) persisted incidents
    List {
        /// Include resolved incidents
        #[arg(long)]
        all: bool,
        #[arg(long)]
        json: bool,
    },
    /// Show full sanitized details for a single incident
    Show {
        id: String,
        #[arg(long)]
        json: bool,
    },
    /// Mark an incident as resolved
    Resolve {
        id: String,
        #[arg(long)]
        json: bool,
    },
}

fn make_store(cli: &Cli, dedup_secs: u64) -> IncidentStore {
    cli.incidents_dir.as_ref().map_or_else(
        || {
            let default = IncidentStore::discover();
            IncidentStore::new(default.dir().to_path_buf(), dedup_secs)
        },
        |dir| IncidentStore::new(dir.clone(), dedup_secs),
    )
}

fn run() -> Result<(), Box<dyn std::error::Error>> {
    let cli = Cli::parse();

    match &cli.command {
        Command::Watch { dedup_secs } => {
            let store = make_store(&cli, *dedup_secs);
            watch_journal(&store)?;
        }
        Command::Ingest {
            unit,
            message,
            source,
            priority,
            json,
        } => {
            let store = make_store(&cli, DEFAULT_DEDUP_WINDOW_SECS);
            let event = match source {
                IncidentSource::Journal => RawIncidentEvent {
                    source: IncidentSource::Journal,
                    severity: IncidentSeverity::from_syslog_priority(*priority),
                    unit: unit.clone(),
                    message: message.clone(),
                    timestamp_sec: None,
                    metadata: BTreeMap::new(),
                },
                IncidentSource::Coredump => parse_coredump_event(unit, message),
                IncidentSource::Pacman => parse_pacman_hook_event(unit, message),
            };
            let outcome = store.ingest(&event)?;
            if *json {
                println!("{}", serde_json::to_string_pretty(&outcome)?);
            } else {
                println!(
                    "{} ({}) occurrences={} dedup={}",
                    outcome.incident.id,
                    outcome.incident.unit,
                    outcome.incident.occurrences,
                    outcome.deduplicated
                );
            }
        }
        Command::List { all, json } => {
            let store = make_store(&cli, DEFAULT_DEDUP_WINDOW_SECS);
            let list = store.list(*all)?;
            if *json {
                println!("{}", serde_json::to_string_pretty(&list)?);
            } else if list.is_empty() {
                println!("No incidents recorded.");
            } else {
                for rec in list {
                    println!(
                        "{} [{:?}/{:?}] x{} {}",
                        rec.id, rec.status, rec.severity, rec.occurrences, rec.summary
                    );
                }
            }
        }
        Command::Show { id, json } => {
            let store = make_store(&cli, DEFAULT_DEDUP_WINDOW_SECS);
            let rec = store.get(id)?;
            if *json {
                println!("{}", serde_json::to_string_pretty(&rec)?);
            } else {
                println!("ID: {} ({:?})", rec.id, rec.status);
                println!(
                    "Unit: {} | Source: {:?} | Occurrences: {}",
                    rec.unit, rec.source, rec.occurrences
                );
                println!("Summary: {}", rec.summary);
                println!("Message:\n{}", rec.sanitized_message);
            }
        }
        Command::Resolve { id, json } => {
            let store = make_store(&cli, DEFAULT_DEDUP_WINDOW_SECS);
            let rec = store.resolve(id)?;
            if *json {
                println!("{}", serde_json::to_string_pretty(&rec)?);
            } else {
                println!("Resolved incident {}", rec.id);
            }
        }
    }

    Ok(())
}

#[cfg(target_os = "linux")]
fn spawn_hyprland_log_guard() {
    use std::os::unix::fs::MetadataExt;
    use std::process::{Command, Stdio};
    use std::time::Duration;

    std::thread::spawn(|| {
        const MAX_ALLOCATED_BYTES: u64 = 8 * 1024 * 1024;
        loop {
            if let Ok(xdg) = std::env::var("XDG_RUNTIME_DIR") {
                let hypr_dir = PathBuf::from(xdg).join("hypr");
                if let Ok(entries) = std::fs::read_dir(&hypr_dir) {
                    for entry in entries.flatten() {
                        let log_path = entry.path().join("hyprland.log");
                        if let Ok(meta) = std::fs::metadata(&log_path) {
                            let allocated = meta.blocks().saturating_mul(512);
                            let logical_len = meta.len();
                            if allocated > MAX_ALLOCATED_BYTES && logical_len > 0 {
                                // Punch holes in-place on tmpfs so Hyprland's non-O_APPEND fd keeps
                                // writing cleanly while freeing tmpfs RAM blocks immediately.
                                let _ = Command::new("fallocate")
                                    .args(["-p", "-o", "0", "-l", &logical_len.to_string()])
                                    .arg(&log_path)
                                    .stdout(Stdio::null())
                                    .stderr(Stdio::null())
                                    .status();
                            }
                        }
                    }
                }
            }
            std::thread::sleep(Duration::from_secs(30));
        }
    });
}

#[cfg(target_os = "linux")]
fn spawn_btrfs_space_guard(incidents_dir: PathBuf, dedup_secs: u64) {
    use std::process::Command;
    use std::time::Duration;

    std::thread::spawn(move || {
        const MIN_FREE_BYTES: u64 = 5 * 1024 * 1024 * 1024; // 5 GiB
        let store = IncidentStore::new(incidents_dir, dedup_secs.max(1800));
        loop {
            if let Ok(out) = Command::new("df")
                .args(["-B1", "--output=avail,pcent", "/"])
                .output()
                && out.status.success()
            {
                let text = String::from_utf8_lossy(&out.stdout);
                if let Some(row) = text.lines().nth(1) {
                    let mut parts = row.split_whitespace();
                    let avail = parts
                        .next()
                        .and_then(|s| s.parse::<u64>().ok())
                        .unwrap_or(u64::MAX);
                    let pcent = parts.next().unwrap_or("0%");
                    if avail < MIN_FREE_BYTES {
                        let gib = avail / (1024 * 1024 * 1024);
                        let event = RawIncidentEvent {
                            source: IncidentSource::Journal,
                            severity: IncidentSeverity::Warning,
                            unit: "btrfs-space-guard".into(),
                            message: format!(
                                "Root Btrfs free space low ({gib} GiB free, {pcent} used). Clean old Snapper snapshots (`snapper list`) or Pacman cache (`paccache -rk2`) before upgrading."
                            ),
                            timestamp_sec: None,
                            metadata: BTreeMap::new(),
                        };
                        if let Ok(outcome) = store.ingest(&event)
                            && !outcome.deduplicated
                        {
                            notify_incident(&outcome.incident);
                        }
                    }
                }
            }
            std::thread::sleep(Duration::from_secs(600));
        }
    });
}

#[cfg(target_os = "linux")]
fn watch_journal(store: &IncidentStore) -> Result<(), Box<dyn std::error::Error>> {
    use std::io::{BufRead, BufReader};
    use std::process::{Command, Stdio};
    use std::time::{Duration, Instant};

    use nuka_heald::parse_journalctl_json_line;
    use tracing::{info, warn};

    spawn_hyprland_log_guard();
    spawn_btrfs_space_guard(store.dir().to_path_buf(), DEFAULT_DEDUP_WINDOW_SECS);
    info!(dir = %store.dir().display(), "starting journalctl error watcher");
    let mut backoff_secs = 1u64;
    loop {
        let started = Instant::now();
        let mut child = match Command::new("journalctl")
            .args(["-p", "err..emerg", "-f", "-o", "json", "-n", "0"])
            .stdout(Stdio::piped())
            .stderr(Stdio::null())
            .spawn()
        {
            Ok(child) => child,
            Err(err) if err.kind() == io::ErrorKind::NotFound => return Err(err.into()),
            Err(err) => {
                warn!(error = %err, backoff_secs, "failed to spawn journalctl; retrying");
                std::thread::sleep(Duration::from_secs(backoff_secs));
                backoff_secs = (backoff_secs * 2).min(30);
                continue;
            }
        };

        if let Some(stdout) = child.stdout.take() {
            let reader = BufReader::new(stdout);
            for line in reader.lines().map_while(Result::ok) {
                if let Some(event) = parse_journalctl_json_line(&line) {
                    match store.ingest(&event) {
                        Ok(outcome) if !outcome.deduplicated => {
                            notify_incident(&outcome.incident);
                        }
                        Ok(_) => {}
                        Err(err) => warn!(error = %err, "failed to persist incident"),
                    }
                }
            }
        }
        let _ = child.wait();
        if started.elapsed() >= Duration::from_secs(30) {
            backoff_secs = 1;
        }
        warn!(backoff_secs, "journalctl stream ended; restarting watcher");
        std::thread::sleep(Duration::from_secs(backoff_secs));
        backoff_secs = (backoff_secs * 2).min(30);
    }
}

#[cfg(target_os = "linux")]
fn notify_incident(incident: &nuka_heald::IncidentRecord) {
    use std::process::{Command, Stdio};
    use std::sync::atomic::{AtomicUsize, Ordering};

    const MAX_ACTIVE_NOTIFIERS: usize = 4;
    static ACTIVE_NOTIFIERS: AtomicUsize = AtomicUsize::new(0);

    struct NotifierSlot;
    impl Drop for NotifierSlot {
        fn drop(&mut self) {
            ACTIVE_NOTIFIERS.fetch_sub(1, Ordering::AcqRel);
        }
    }

    let mut cur = ACTIVE_NOTIFIERS.load(Ordering::Acquire);
    loop {
        if cur >= MAX_ACTIVE_NOTIFIERS {
            return;
        }
        match ACTIVE_NOTIFIERS.compare_exchange_weak(
            cur,
            cur + 1,
            Ordering::AcqRel,
            Ordering::Acquire,
        ) {
            Ok(_) => break,
            Err(next) => cur = next,
        }
    }

    let title = format!("NukaOS Incident: {}", incident.unit);
    let body = format!("{} (id: {})", incident.summary, incident.id);
    let inc_id = incident.id.clone();

    std::thread::spawn(move || {
        let _slot = NotifierSlot;
        let _ = Command::new("nuka-sound")
            .arg("error-low")
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .status();

        if let Ok(out) = Command::new("timeout")
            .args([
                "60",
                "notify-send",
                "--app-name=nuka-heald",
                "--urgency=critical",
                "--action=ask-ai=Ask AI",
                "--",
                &title,
                &body,
            ])
            .output()
            && out.status.success()
            && String::from_utf8_lossy(&out.stdout).trim() == "ask-ai"
        {
            let prompt = format!("Diagnose NukaOS incident {inc_id} ({title}): {body}");
            let _ = Command::new("nuka-ai-drawer")
                .args(["--prompt", &prompt])
                .stdout(Stdio::null())
                .stderr(Stdio::null())
                .status();
        }
    });
}

#[cfg(not(target_os = "linux"))]
#[allow(clippy::unnecessary_wraps)]
fn watch_journal(_store: &IncidentStore) -> Result<(), Box<dyn std::error::Error>> {
    eprintln!(
        "nuka-heald: journalctl live watch requires Linux; use `nuka-heald ingest` on this host."
    );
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
            eprintln!("nuka-heald error: {err}");
            ExitCode::FAILURE
        }
    }
}
