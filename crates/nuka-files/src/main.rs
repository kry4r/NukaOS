use std::path::PathBuf;
use std::process::ExitCode;

use clap::{Parser, Subcommand};
use nuka_core::NukaPaths;
use nuka_files::{
    FilesWorkspace, SortKey, copy_smart, mkdir_safe, move_to_trash, read_preview, rename_safe,
    set_executable, stat_detailed,
};
use nuka_indexd::{DaemonRequest, PathIndex, SearchQuery, default_socket_path, request_unix};

#[derive(Debug, Parser)]
#[command(
    name = "nuka-files",
    version,
    about = "NukaOS native Linux file manager Rust engine (list, UDS search, preview, reflink copy, trash, POSIX perms)"
)]
struct Cli {
    #[command(subcommand)]
    command: Command,
}

#[derive(Debug, Subcommand)]
enum Command {
    /// List a directory using the multi-tab workspace model
    List {
        path: Option<PathBuf>,
        #[arg(long)]
        hidden: bool,
        #[arg(long)]
        json: bool,
    },
    /// Instant 3-gram fuzzy file search via resident `nuka-indexd` UDS daemon (or scoped fallback)
    Search {
        query: String,
        #[arg(long)]
        root: Option<PathBuf>,
        #[arg(long, default_value_t = 30)]
        limit: usize,
        #[arg(long)]
        json: bool,
    },
    /// Read safe code/text preview metadata for a file
    Preview {
        path: PathBuf,
        #[arg(long)]
        json: bool,
    },
    /// Inspect detailed Linux/POSIX permissions, size, and symlink target
    Stat {
        path: PathBuf,
        #[arg(long)]
        json: bool,
    },
    /// Create a new directory safely inside parent
    Mkdir { parent: PathBuf, name: String },
    /// Atomically rename a file or folder inside its parent directory
    Rename { src: PathBuf, new_name: String },
    /// Move a file or folder to Freedesktop Trash (with .trashinfo sidecar)
    Trash { path: PathBuf },
    /// Toggle POSIX executable bit (+x / -x) on a file
    ChmodExec {
        path: PathBuf,
        #[arg(long)]
        disable: bool,
    },
    /// Smart copy (Btrfs copy-on-write reflink on Linux with recursive fallback)
    Copy { src: PathBuf, dst: PathBuf },
}

fn run() -> Result<(), Box<dyn std::error::Error>> {
    let cli = Cli::parse();
    match cli.command {
        Command::List { path, hidden, json } => {
            let target = path.unwrap_or_else(NukaPaths::home_dir);
            let mut ws = FilesWorkspace::new_at(&target)?;
            ws.tabs[0].show_hidden = hidden;
            ws.tabs[0].rows =
                nuka_files::workspace::list_directory(&target, hidden, SortKey::Name)?;
            if json {
                println!("{}", serde_json::to_string_pretty(&ws)?);
            } else {
                for r in &ws.tabs[0].rows {
                    println!("{:<8} {:>10}  {}", r.ext, r.size_display, r.name);
                }
            }
        }
        Command::Search {
            query,
            root,
            limit,
            json,
        } => {
            let sock = default_socket_path();
            let hits = if let Ok(resp) = request_unix(
                &sock,
                &DaemonRequest::Query {
                    query: query.clone(),
                    root: root.clone(),
                    limit,
                },
            ) && resp.ok
            {
                resp.hits
            } else {
                let dir = root.unwrap_or_else(NukaPaths::home_dir);
                let mut idx = PathIndex::new();
                let _ = idx.index_directory(&dir);
                idx.search(&SearchQuery::parse(&query, limit))
            };
            if json {
                println!("{}", serde_json::to_string_pretty(&hits)?);
            } else {
                for h in &hits {
                    println!("{}", h.path.display());
                }
            }
        }
        Command::Preview { path, json } => {
            let snippet = read_preview(&path, 8192)?;
            if json {
                println!("{}", serde_json::to_string_pretty(&snippet)?);
            } else {
                println!(
                    "{} ({}, {} lines)\n{}",
                    snippet.path.display(),
                    snippet.language_hint,
                    snippet.line_count,
                    snippet.text_preview
                );
            }
        }
        Command::Stat { path, json } => {
            let st = stat_detailed(&path)?;
            if json {
                println!("{}", serde_json::to_string_pretty(&st)?);
            } else {
                println!(
                    "{} ({})  {}  {}",
                    st.mode_rwx, st.mode_octal, st.size_bytes, st.name
                );
            }
        }
        Command::Mkdir { parent, name } => {
            let created = mkdir_safe(&parent, &name)?;
            println!("{}", created.display());
        }
        Command::Rename { src, new_name } => {
            let dst = rename_safe(&src, &new_name)?;
            println!("{}", dst.display());
        }
        Command::Trash { path } => {
            let out = move_to_trash(&path, None)?;
            println!("{}", serde_json::to_string_pretty(&out)?);
        }
        Command::ChmodExec { path, disable } => {
            let st = set_executable(&path, !disable)?;
            println!("{}", serde_json::to_string_pretty(&st)?);
        }
        Command::Copy { src, dst } => {
            let out = copy_smart(&src, &dst)?;
            println!(
                "copied {} bytes ({:?}) -> {}",
                out.bytes,
                out.mode,
                out.dst.display()
            );
        }
    }
    Ok(())
}

fn main() -> ExitCode {
    match run() {
        Ok(()) => ExitCode::SUCCESS,
        Err(err) => {
            eprintln!("nuka-files error: {err}");
            ExitCode::FAILURE
        }
    }
}
