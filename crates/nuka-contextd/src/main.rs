use std::io::{self, Read};
use std::path::PathBuf;
use std::process::ExitCode;

use clap::{Parser, Subcommand};
use nuka_contextd::{ContextConfig, ContextStore, RecordOutcome, SearchDomain, WindowEntry};

#[derive(Debug, Parser)]
#[command(
    name = "nuka-contextd",
    version,
    about = "NukaOS Local Context Bus daemon & CLI (files, mail, clipboard, active windows)"
)]
struct Cli {
    /// Override persisted context state JSON path
    #[arg(long, global = true)]
    state_path: Option<PathBuf>,

    /// Override watched/indexed home root directory
    #[arg(long, global = true)]
    root: Option<PathBuf>,

    /// Override local nuka-mail directory
    #[arg(long, global = true)]
    mail_dir: Option<PathBuf>,

    #[command(subcommand)]
    command: Command,
}

#[derive(Debug, Subcommand)]
enum Command {
    /// Print a unified snapshot across active window, clipboard, recent files, and mail
    Snapshot {
        #[arg(long)]
        json: bool,
        /// Rescan watched roots for recently modified files before printing
        #[arg(long)]
        refresh_files: bool,
    },
    /// Search across files, mail, clipboard, and window history
    Search {
        query: String,
        #[arg(long, value_enum, default_value_t = SearchDomain::All)]
        domain: SearchDomain,
        #[arg(long, default_value_t = 20)]
        limit: usize,
        #[arg(long)]
        json: bool,
    },
    /// Record a clipboard item through the privacy blacklist & secret redactor
    RecordClipboard {
        /// Clipboard text (reads from stdin when omitted)
        #[arg(long)]
        text: Option<String>,
        #[arg(long)]
        app_class: Option<String>,
        #[arg(long)]
        window_title: Option<String>,
        #[arg(long)]
        json: bool,
    },
    /// Record an active window focus change
    RecordWindow {
        #[arg(long)]
        class: String,
        #[arg(long)]
        title: String,
        #[arg(long, default_value = "")]
        address: String,
        #[arg(long, default_value = "1")]
        workspace: String,
        #[arg(long)]
        fullscreen: bool,
        #[arg(long)]
        pid: Option<u32>,
        #[arg(long)]
        cwd: Option<String>,
        #[arg(long)]
        json: bool,
    },
    /// Run background context daemon (Hyprland socket2 + periodic clipboard/file refresh on Linux)
    Serve {
        /// Periodic light refresh interval in seconds
        #[arg(long, default_value_t = 15)]
        poll_secs: u64,
    },
}

fn build_store(cli: &Cli) -> ContextStore {
    let mut cfg = ContextConfig::discover();
    if let Some(p) = &cli.state_path {
        cfg.state_path.clone_from(p);
    }
    if let Some(r) = &cli.root {
        cfg.home_roots = vec![r.clone()];
    }
    if let Some(m) = &cli.mail_dir {
        cfg.mail_dir.clone_from(m);
    }
    ContextStore::new(cfg)
}

fn run() -> Result<(), Box<dyn std::error::Error>> {
    let cli = Cli::parse();
    let store = build_store(&cli);

    match cli.command {
        Command::Snapshot {
            json,
            refresh_files,
        } => cmd_snapshot(&store, json, refresh_files)?,
        Command::Search {
            query,
            domain,
            limit,
            json,
        } => cmd_search(&store, &query, domain, limit, json)?,
        Command::RecordClipboard {
            text,
            app_class,
            window_title,
            json,
        } => cmd_record_clipboard(
            &store,
            text,
            app_class.as_deref(),
            window_title.as_deref(),
            json,
        )?,
        Command::RecordWindow {
            class,
            title,
            address,
            workspace,
            fullscreen,
            pid,
            cwd,
            json,
        } => cmd_record_window(
            &store,
            WindowEntry {
                address,
                class,
                title,
                workspace,
                fullscreen,
                pid,
                cwd,
                focused_at_sec: 0,
            },
            json,
        )?,
        Command::Serve { poll_secs } => serve_daemon(&store, poll_secs)?,
    }

    Ok(())
}

fn cmd_snapshot(
    store: &ContextStore,
    json: bool,
    refresh_files: bool,
) -> Result<(), Box<dyn std::error::Error>> {
    let snap = store.snapshot(refresh_files)?;
    if json {
        println!("{}", serde_json::to_string_pretty(&snap)?);
    } else {
        println!(
            "Workspace: {} | Fullscreen: {} | Privacy paused: {}",
            snap.active_workspace.as_deref().unwrap_or("-"),
            snap.fullscreen,
            snap.privacy_paused
        );
        if let Some(win) = &snap.active_window {
            println!("Active window: [{}] {}", win.class, win.title);
        }
        println!(
            "Clipboard: {} recent (total {}) | Recent files: {} | Unread mail: {}",
            snap.recent_clipboard.len(),
            snap.totals.clipboard_entries,
            snap.recent_files.len(),
            snap.unread_mail_count
        );
    }
    Ok(())
}

fn cmd_search(
    store: &ContextStore,
    query: &str,
    domain: SearchDomain,
    limit: usize,
    json: bool,
) -> Result<(), Box<dyn std::error::Error>> {
    let res = store.search(query, domain, limit)?;
    if json {
        println!("{}", serde_json::to_string_pretty(&res)?);
    } else {
        println!("{} hits for '{}'", res.total_hits, res.query);
        for f in &res.files {
            println!("[file] {}", f.path.display());
        }
        for m in &res.mail {
            println!("[mail] {} — {}", m.from, m.subject);
        }
        for c in &res.clipboard {
            let preview: String = c.content.chars().take(80).collect();
            println!("[clip] {preview}");
        }
        for w in &res.windows {
            println!("[win ] [{}] {}", w.class, w.title);
        }
    }
    Ok(())
}

fn cmd_record_clipboard(
    store: &ContextStore,
    text: Option<String>,
    app_class: Option<&str>,
    window_title: Option<&str>,
    json: bool,
) -> Result<(), Box<dyn std::error::Error>> {
    let payload = if let Some(t) = text {
        t
    } else {
        let mut buf = String::new();
        io::stdin().read_to_string(&mut buf)?;
        buf
    };
    let outcome = store.record_clipboard(&payload, app_class, window_title)?;
    if json {
        println!("{}", serde_json::to_string_pretty(&outcome)?);
    } else {
        match outcome {
            RecordOutcome::Recorded { entry } => {
                println!("recorded {} (redacted={})", entry.id, entry.redacted);
            }
            RecordOutcome::BlockedPrivacy { reason, .. } => {
                println!("blocked: {reason}");
            }
            RecordOutcome::IgnoredEmpty => println!("ignored empty clipboard"),
        }
    }
    Ok(())
}

fn cmd_record_window(
    store: &ContextStore,
    entry: WindowEntry,
    json: bool,
) -> Result<(), Box<dyn std::error::Error>> {
    let outcome = store.record_window(entry)?;
    if json {
        println!("{}", serde_json::to_string_pretty(&outcome)?);
    } else {
        match outcome {
            RecordOutcome::Recorded { entry } => {
                println!("recorded window [{}] {}", entry.class, entry.title);
            }
            RecordOutcome::BlockedPrivacy { reason, .. } => {
                println!("blocked: {reason}");
            }
            RecordOutcome::IgnoredEmpty => println!("ignored"),
        }
    }
    Ok(())
}

#[cfg(target_os = "linux")]
#[allow(clippy::unnecessary_wraps)]
fn serve_daemon(store: &ContextStore, poll_secs: u64) -> Result<(), Box<dyn std::error::Error>> {
    use std::io::{BufRead, BufReader};
    use std::os::unix::net::UnixStream;
    use std::thread;
    use std::time::Duration;

    use nuka_contextd::{hypr_socket2_path, parse_hypr_event};
    use tracing::{info, warn};

    let _ = store.refresh_recent_files(6);

    let bg_store = store.clone();
    let interval = Duration::from_secs(poll_secs.max(3));
    thread::spawn(move || {
        loop {
            if let Some(clip) = read_wayland_clipboard() {
                let _ = bg_store.record_clipboard(&clip, None, None);
            }
            let _ = bg_store.refresh_recent_files(6);
            thread::sleep(interval);
        }
    });

    loop {
        if let Some(sock_path) = hypr_socket2_path()
            && sock_path.exists()
        {
            info!(socket = %sock_path.display(), "connecting to Hyprland socket2");
            match UnixStream::connect(&sock_path) {
                Ok(stream) => {
                    let reader = BufReader::new(stream);
                    for line in reader.lines().map_while(Result::ok) {
                        if let Some(event) = parse_hypr_event(&line) {
                            apply_hypr_socket_event(store, event);
                        }
                    }
                }
                Err(err) => {
                    warn!(error = %err, "failed to connect to Hyprland socket2; retrying");
                }
            }
        }
        thread::sleep(Duration::from_secs(2));
    }
}

#[cfg(target_os = "linux")]
fn apply_hypr_socket_event(store: &ContextStore, event: nuka_contextd::HyprSocketEvent) {
    use nuka_contextd::HyprSocketEvent;

    match event {
        HyprSocketEvent::ActiveWindow { class, title } => {
            let _ = store.record_window(WindowEntry {
                address: String::new(),
                class,
                title,
                workspace: String::new(),
                fullscreen: false,
                pid: None,
                cwd: None,
                focused_at_sec: 0,
            });
        }
        HyprSocketEvent::ActiveWindowV2 { address } => {
            if let Some(win) = query_active_window_hyprctl(&address) {
                let _ = store.record_window(win);
            }
        }
        HyprSocketEvent::Workspace { name, .. } => {
            let _ = store.update_workspace_state(Some(name), None);
        }
        HyprSocketEvent::Fullscreen { active } => {
            let _ = store.update_workspace_state(None, Some(active));
        }
    }
}

#[cfg(target_os = "linux")]
fn read_wayland_clipboard() -> Option<String> {
    use std::process::Command;

    if let Ok(out) = Command::new("wl-paste")
        .args(["--no-newline", "--type", "text"])
        .output()
        && out.status.success()
    {
        let text = String::from_utf8_lossy(&out.stdout).into_owned();
        if !text.trim().is_empty() {
            return Some(text);
        }
    }
    if let Ok(out) = Command::new("cliphist").arg("list").output()
        && out.status.success()
        && let Some(first_line) = String::from_utf8_lossy(&out.stdout).lines().next()
        && let Ok(decoded) = Command::new("cliphist")
            .args(["decode", first_line])
            .output()
        && decoded.status.success()
    {
        let text = String::from_utf8_lossy(&decoded.stdout).into_owned();
        if !text.trim().is_empty() {
            return Some(text);
        }
    }
    None
}

#[cfg(target_os = "linux")]
fn query_active_window_hyprctl(fallback_addr: &str) -> Option<WindowEntry> {
    let out = std::process::Command::new("hyprctl")
        .args(["-j", "activewindow"])
        .output()
        .ok()?;
    if !out.status.success() {
        return None;
    }
    let val: serde_json::Value = serde_json::from_slice(&out.stdout).ok()?;
    let class = val["class"].as_str().unwrap_or_default().to_owned();
    let title = val["title"].as_str().unwrap_or_default().to_owned();
    if class.is_empty() && title.is_empty() {
        return None;
    }
    let address = val["address"]
        .as_str()
        .map_or_else(|| fallback_addr.to_owned(), str::to_owned);
    let workspace = val["workspace"]["name"]
        .as_str()
        .map(str::to_owned)
        .or_else(|| val["workspace"]["id"].as_i64().map(|n| n.to_string()))
        .unwrap_or_else(|| "1".to_owned());
    let fullscreen = val["fullscreen"].as_i64().is_some_and(|v| v != 0)
        || val["fullscreen"].as_bool().unwrap_or(false);
    let pid = val["pid"].as_u64().and_then(|v| u32::try_from(v).ok());
    let cwd = pid.and_then(|p| {
        std::fs::read_link(format!("/proc/{p}/cwd"))
            .ok()
            .map(|path| path.display().to_string())
    });
    Some(WindowEntry {
        address,
        class,
        title,
        workspace,
        fullscreen,
        pid,
        cwd,
        focused_at_sec: 0,
    })
}

#[cfg(not(target_os = "linux"))]
fn serve_daemon(store: &ContextStore, _poll_secs: u64) -> Result<(), Box<dyn std::error::Error>> {
    let files = store.refresh_recent_files(6)?;
    eprintln!(
        "nuka-contextd: Hyprland socket2 live loop is Linux-only; refreshed {} recent files and exited cleanly.",
        files.len()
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
            eprintln!("nuka-contextd error: {err}");
            ExitCode::FAILURE
        }
    }
}
