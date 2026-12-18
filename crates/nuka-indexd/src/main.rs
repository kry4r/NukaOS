use std::path::PathBuf;
use std::process::ExitCode;

use clap::{Parser, Subcommand};
use nuka_core::NukaPaths;
use nuka_indexd::{PathIndex, SearchQuery};

#[derive(Debug, Parser)]
#[command(
    name = "nuka-indexd",
    version,
    about = "NukaOS high-speed in-memory Path Arena & 3-gram file search engine"
)]
struct Cli {
    #[arg(long, global = true)]
    root: Option<PathBuf>,

    #[command(subcommand)]
    command: Command,
}

#[derive(Debug, Subcommand)]
enum Command {
    /// Index a directory and run an instant search query (supports `ext:rs`, `is:dir`)
    Query {
        query: String,
        #[arg(long, default_value_t = 30)]
        limit: usize,
        #[arg(long)]
        json: bool,
    },
    /// Show index statistics for a directory
    Stats {
        #[arg(long)]
        json: bool,
    },
}

fn run() -> Result<(), Box<dyn std::error::Error>> {
    let cli = Cli::parse();
    let root = cli.root.unwrap_or_else(NukaPaths::home_dir);
    let mut index = PathIndex::new();
    let stats = index.index_directory(&root);

    match cli.command {
        Command::Stats { json } => {
            if json {
                println!("{}", serde_json::to_string_pretty(&stats)?);
            } else {
                println!(
                    "Indexed {} entries ({} trigrams) in {}ms",
                    stats.total_entries, stats.total_trigrams, stats.scan_ms
                );
            }
        }
        Command::Query { query, limit, json } => {
            let hits = index.search(&SearchQuery::parse(&query, limit));
            if json {
                println!("{}", serde_json::to_string_pretty(&hits)?);
            } else {
                for h in &hits {
                    let kind = if h.is_dir { "DIR " } else { "FILE" };
                    println!("[{kind}] {} ({})", h.path.display(), h.size);
                }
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
