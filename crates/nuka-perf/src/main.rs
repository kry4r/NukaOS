use std::process::ExitCode;
use std::thread;
use std::time::Duration;

use clap::{Parser, Subcommand};
use nuka_perf::PerfSampler;

#[derive(Debug, Parser)]
#[command(
    name = "nuka-perf",
    version,
    about = "Ultra-lightweight pure-Rust performance telemetry engine for NukaOS"
)]
struct Cli {
    #[command(subcommand)]
    command: Command,
}

#[derive(Debug, Subcommand)]
enum Command {
    /// Print a single telemetry snapshot.
    Snapshot {
        #[arg(long)]
        json: bool,
    },
    /// Stream newline-delimited JSON snapshots with rolling sparklines.
    Watch {
        #[arg(long, default_value_t = 1200)]
        interval_ms: u64,
    },
}

fn main() -> ExitCode {
    let cli = Cli::parse();
    let mut sampler = PerfSampler::default();
    match cli.command {
        Command::Snapshot { json } => {
            // Prime delta counters briefly on Linux
            let _ = sampler.sample();
            thread::sleep(Duration::from_millis(120));
            let snap = sampler.sample();
            if json {
                match serde_json::to_string_pretty(&snap) {
                    Ok(s) => println!("{s}"),
                    Err(e) => {
                        eprintln!("nuka-perf: {e}");
                        return ExitCode::FAILURE;
                    }
                }
            } else {
                println!(
                    "CPU {:.1}% | RAM {:.1}/{:.1} GiB ({:.0}%) | GPU {:.1}% | NET ↓{:.2} ↑{:.2} MB/s",
                    snap.cpu_percent,
                    snap.ram_used_gib,
                    snap.ram_total_gib,
                    snap.ram_percent,
                    snap.gpu_percent,
                    snap.net_rx_mbs,
                    snap.net_tx_mbs
                );
            }
            ExitCode::SUCCESS
        }
        Command::Watch { interval_ms } => {
            let step = Duration::from_millis(interval_ms.clamp(400, 10_000));
            let _ = sampler.sample();
            loop {
                thread::sleep(step);
                let snap = sampler.sample();
                if let Ok(line) = serde_json::to_string(&snap) {
                    println!("{line}");
                }
            }
        }
    }
}
