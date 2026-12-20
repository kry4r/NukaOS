use std::process::ExitCode;
use std::thread;
use std::time::Duration;

use clap::{Parser, Subcommand};
use nuka_media::{control_player, query_media_snapshot, select_player};

#[derive(Debug, Parser)]
#[command(
    name = "nuka-media",
    version,
    about = "MPRIS2 music & video monitor/controller for NukaOS Dynamic Media Island"
)]
struct Cli {
    #[command(subcommand)]
    command: Command,
}

#[derive(Debug, Subcommand)]
enum Command {
    /// Print current multi-source media snapshot.
    Status {
        #[arg(long)]
        json: bool,
    },
    /// Stream newline-delimited JSON snapshots whenever state changes.
    Watch {
        #[arg(long, default_value_t = 900)]
        interval_ms: u64,
    },
    /// Toggle play/pause on the active or specified player.
    PlayPause {
        #[arg(short, long)]
        player: Option<String>,
    },
    /// Skip to next track/video.
    Next {
        #[arg(short, long)]
        player: Option<String>,
    },
    /// Go to previous track/video.
    Previous {
        #[arg(short, long)]
        player: Option<String>,
    },
    /// Toggle shuffle on active or specified player.
    Shuffle {
        #[arg(short, long)]
        player: Option<String>,
    },
    /// Seek to absolute position in seconds.
    Seek {
        seconds: f64,
        #[arg(short, long)]
        player: Option<String>,
    },
    /// Pin a specific player ID as the active Dynamic Island hero source.
    Select { player: String },
}

fn main() -> ExitCode {
    let cli = Cli::parse();
    let res: Result<(), String> = match cli.command {
        Command::Status { json } => {
            let snap = query_media_snapshot();
            if json {
                serde_json::to_string_pretty(&snap)
                    .map_err(|e| e.to_string())
                    .map(|s| println!("{s}"))
            } else if snap.players.is_empty() {
                println!("No active media players");
                Ok(())
            } else {
                for p in &snap.players {
                    println!(
                        "[{:?}] {} — {} ({})",
                        p.status, p.app_name, p.title, p.artist
                    );
                }
                Ok(())
            }
        }
        Command::Watch { interval_ms } => {
            let step = Duration::from_millis(interval_ms.clamp(250, 5000));
            let mut last = String::new();
            loop {
                let snap = query_media_snapshot();
                if let Ok(line) = serde_json::to_string(&snap)
                    && line != last
                {
                    println!("{line}");
                    last = line;
                }
                thread::sleep(step);
            }
        }
        Command::PlayPause { player } => {
            control_player("play-pause", player.as_deref(), None).map_err(|e| e.to_string())
        }
        Command::Next { player } => {
            control_player("next", player.as_deref(), None).map_err(|e| e.to_string())
        }
        Command::Previous { player } => {
            control_player("previous", player.as_deref(), None).map_err(|e| e.to_string())
        }
        Command::Shuffle { player } => {
            control_player("shuffle", player.as_deref(), Some("Toggle")).map_err(|e| e.to_string())
        }
        Command::Seek { seconds, player } => {
            let s = format!("{seconds:.1}");
            control_player("position", player.as_deref(), Some(&s)).map_err(|e| e.to_string())
        }
        Command::Select { player } => select_player(&player).map_err(|e| e.to_string()),
    };

    match res {
        Ok(()) => ExitCode::SUCCESS,
        Err(msg) => {
            eprintln!("nuka-media: {msg}");
            ExitCode::FAILURE
        }
    }
}
