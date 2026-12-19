use std::io::{self, Write as _};
use std::path::{Path, PathBuf};
use std::process::ExitCode;

use clap::{Parser, Subcommand};
use nuka_core::NukaPaths;
use nuka_indexd::{
    DaemonRequest, PathIndex, SearchHit, SearchQuery, default_socket_path, request_unix, serve_unix,
};

#[derive(Debug, Parser)]
#[command(
    name = "nuka-indexd",
    version,
    about = "NukaOS high-speed in-memory Path Arena & 3-gram file search daemon"
)]
struct Cli {
    #[arg(long, global = true)]
    root: Option<PathBuf>,

    #[arg(long, global = true)]
    socket: Option<PathBuf>,

    #[command(subcommand)]
    command: Command,
}

#[derive(Debug, Subcommand)]
enum Command {
    /// Run resident in-memory index daemon listening on `$XDG_RUNTIME_DIR/nuka/indexd.sock`
    Serve {
        /// Fallback rescan period when filesystem notifications are unavailable
        #[arg(long, default_value_t = 45)]
        refresh_secs: u64,
    },
    /// Run an instant search query (hits resident UDS daemon first, <1ms; supports `ext:rs`, `is:dir`)
    Query {
        query: String,
        #[arg(long, default_value_t = 30)]
        limit: usize,
        #[arg(long)]
        json: bool,
        #[arg(long)]
        no_daemon: bool,
    },
    /// Dump indexed paths straight from RAM (for ultra-fast Rofi file launcher integration)
    List {
        #[arg(long, default_value_t = 3000)]
        limit: usize,
        #[arg(long)]
        json: bool,
        #[arg(long)]
        rofi: bool,
        #[arg(long)]
        no_daemon: bool,
    },
    /// Trigger an immediate refresh on the resident daemon
    Refresh,
    /// Show index statistics for a directory or running daemon
    Stats {
        #[arg(long)]
        json: bool,
    },
}

fn classify_rofi_icon(hit: &SearchHit) -> &'static str {
    if hit.is_dir {
        return "nuka-files";
    }
    let ext = hit
        .path
        .extension()
        .and_then(|e| e.to_str())
        .unwrap_or("")
        .to_ascii_lowercase();
    match ext.as_str() {
        "mp4" | "mkv" | "webm" | "mov" | "avi" | "flv" | "ts" | "m2ts" | "m4v" | "mp3" | "flac"
        | "ogg" | "opus" | "wav" | "m4a" | "aac" | "m3u" | "m3u8" | "pls" => "nuka-player",
        _ => "nuka-files",
    }
}

fn format_home_short(path: &Path, home: &Path) -> String {
    if let Ok(rel) = path.strip_prefix(home) {
        let s = rel.to_string_lossy().replace('\\', "/");
        if s.is_empty() {
            "~".to_owned()
        } else {
            format!("~/{s}")
        }
    } else {
        path.display().to_string()
    }
}

#[allow(clippy::too_many_lines)]
fn run() -> Result<(), Box<dyn std::error::Error>> {
    let cli = Cli::parse();
    let home = NukaPaths::home_dir();
    let root = cli.root.clone().unwrap_or_else(|| home.clone());
    let sock = cli.socket.unwrap_or_else(default_socket_path);

    match cli.command {
        Command::Serve { refresh_secs } => {
            serve_unix(&root, &sock, refresh_secs)?;
        }
        Command::Refresh => {
            let resp = request_unix(&sock, &DaemonRequest::Refresh)?;
            println!("{}", serde_json::to_string_pretty(&resp)?);
        }
        Command::Stats { json } => {
            let stats = if (cli.root.is_none() || root == home)
                && let Ok(resp) = request_unix(&sock, &DaemonRequest::Stats)
                && resp.ok
                && let Some(s) = resp.stats
            {
                s
            } else {
                let mut index = PathIndex::new();
                index.index_directory(&root)
            };
            if json {
                println!("{}", serde_json::to_string_pretty(&stats)?);
            } else {
                println!(
                    "Indexed {} entries ({} trigrams) in {}ms",
                    stats.total_entries, stats.total_trigrams, stats.scan_ms
                );
            }
        }
        Command::Query {
            query,
            limit,
            json,
            no_daemon,
        } => {
            let hits = if !no_daemon
                && let Ok(resp) = request_unix(
                    &sock,
                    &DaemonRequest::Query {
                        query: query.clone(),
                        root: cli.root.clone(),
                        limit,
                    },
                )
                && resp.ok
                && (!resp.hits.is_empty() || cli.root.is_none() || root.starts_with(&home))
            {
                resp.hits
            } else {
                let mut index = PathIndex::new();
                let _ = index.index_directory(&root);
                index.search(&SearchQuery::parse(&query, limit))
            };
            let mut out = io::BufWriter::new(io::stdout().lock());
            if json {
                if let Err(err) = writeln!(out, "{}", serde_json::to_string_pretty(&hits)?)
                    && err.kind() != io::ErrorKind::BrokenPipe
                {
                    return Err(err.into());
                }
            } else {
                for h in &hits {
                    let kind = if h.is_dir { "DIR " } else { "FILE" };
                    if let Err(err) = writeln!(out, "[{kind}] {} ({})", h.path.display(), h.size) {
                        if err.kind() == io::ErrorKind::BrokenPipe {
                            return Ok(());
                        }
                        return Err(err.into());
                    }
                }
            }
            if let Err(err) = out.flush()
                && err.kind() != io::ErrorKind::BrokenPipe
            {
                return Err(err.into());
            }
        }
        Command::List {
            limit,
            json,
            rofi,
            no_daemon,
        } => {
            let hits = if !no_daemon
                && let Ok(resp) = request_unix(
                    &sock,
                    &DaemonRequest::List {
                        root: cli.root.clone(),
                        limit,
                    },
                )
                && resp.ok
                && (!resp.hits.is_empty() || cli.root.is_none() || root.starts_with(&home))
            {
                resp.hits
            } else {
                let mut index = PathIndex::new();
                let _ = index.index_directory(&root);
                index.list_entries(cli.root.as_deref(), limit)
            };
            let mut out = io::BufWriter::new(io::stdout().lock());
            if json {
                if let Err(err) = writeln!(out, "{}", serde_json::to_string_pretty(&hits)?)
                    && err.kind() != io::ErrorKind::BrokenPipe
                {
                    return Err(err.into());
                }
            } else if rofi {
                for h in &hits {
                    let display = format_home_short(&h.path, &home);
                    let icon = classify_rofi_icon(h);
                    if let Err(err) = writeln!(out, "{display}\0icon\x1f{icon}") {
                        if err.kind() == io::ErrorKind::BrokenPipe {
                            return Ok(());
                        }
                        return Err(err.into());
                    }
                }
            } else {
                for h in &hits {
                    if let Err(err) = writeln!(out, "{}", h.path.display()) {
                        if err.kind() == io::ErrorKind::BrokenPipe {
                            return Ok(());
                        }
                        return Err(err.into());
                    }
                }
            }
            if let Err(err) = out.flush()
                && err.kind() != io::ErrorKind::BrokenPipe
            {
                return Err(err.into());
            }
        }
    }
    Ok(())
}

fn main() -> ExitCode {
    match run() {
        Ok(()) => ExitCode::SUCCESS,
        Err(err) => {
            eprintln!("nuka-indexd error: {err}");
            ExitCode::FAILURE
        }
    }
}
