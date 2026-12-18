use std::path::PathBuf;
use std::process::ExitCode;

use clap::{Parser, Subcommand};
use nuka_core::NukaPaths;
use nuka_files::{FilesWorkspace, SortKey, copy_smart, read_preview};
use nuka_indexd::{PathIndex, SearchQuery};

#[derive(Debug, Parser)]
#[command(
    name = "nuka-files",
    version,
    about = "NukaOS Arke-modeled file manager backend & CLI (list, instant search, preview, smart copy)"
)]
struct Cli {
    #[command(subcommand)]
    command: Command,
}

#[derive(Debug, Subcommand)]
enum Command {
    /// List a directory using the Arke workspace model
    List {
        path: Option<PathBuf>,
        #[arg(long)]
        hidden: bool,
        #[arg(long)]
        json: bool,
    },
    /// Instant 3-gram fuzzy file search via `nuka-indexd`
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
    /// Smart copy (Btrfs copy-on-write reflink on Linux with automatic fallback)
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
            let dir = root.unwrap_or_else(NukaPaths::home_dir);
            let mut idx = PathIndex::new();
            let _ = idx.index_directory(&dir);
            let hits = idx.search(&SearchQuery::parse(&query, limit));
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
