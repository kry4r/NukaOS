use std::io;
use std::path::PathBuf;
use std::process::ExitCode;

use clap::{Parser, Subcommand};
use nuka_schedd::{
    RuntimeSignals, SchedExtAvailability, ScheddLiveState, SchedulerConfig, SchedulerEngine,
    default_config_path, default_state_path, read_live_state,
};

#[derive(Debug, Parser)]
#[command(
    name = "nuka-schedd",
    version,
    about = "NukaOS Hyprland IPC dynamic scheduler daemon & CLI"
)]
struct Cli {
    /// Override scheduler.toml path (default: ~/.config/nuka/scheduler.toml)
    #[arg(long, global = true)]
    config: Option<PathBuf>,

    /// Override live state JSON path (default: $XDG_RUNTIME_DIR/nuka/schedd-state.json)
    #[arg(long, global = true)]
    state_path: Option<PathBuf>,

    #[command(subcommand)]
    command: Command,
}

#[derive(Debug, Subcommand)]
enum Command {
    /// Display live scheduler state (from schedd-state.json or default evaluation)
    Status {
        #[arg(long)]
        json: bool,
    },
    /// Evaluate scheduler rules against explicit signals
    Eval {
        #[arg(long, default_value = "")]
        class: String,
        #[arg(long)]
        fullscreen: bool,
        #[arg(long)]
        battery: bool,
        #[arg(long = "process")]
        processes: Vec<String>,
        #[arg(long)]
        json: bool,
    },
    /// Write the default declarative ~/.config/nuka/scheduler.toml
    InitConfig {
        #[arg(long)]
        force: bool,
        #[arg(long)]
        json: bool,
    },
    /// Hot-switch scheduler override (`auto`, `eevdf`, `scx_bpfland`, `scx_lavd`, `scx_lavd_performance`, `scx_lavd_powersave`)
    Override {
        mode: String,
        #[arg(long)]
        json: bool,
    },
    /// Run the live Hyprland socket2 + `UPower` + `/proc` scheduler loop (Linux)
    Serve {
        #[arg(long, default_value_t = 1000)]
        poll_ms: u64,
    },
}

fn run() -> Result<(), Box<dyn std::error::Error>> {
    let cli = Cli::parse();
    let cfg_path = cli.config.unwrap_or_else(default_config_path);
    let state_path = cli.state_path.unwrap_or_else(default_state_path);

    match cli.command {
        Command::Status { json } => {
            let state = if let Some(live) = read_live_state(&state_path)? {
                live
            } else {
                let cfg = SchedulerConfig::load_or_default(&cfg_path)?;
                let avail = SchedExtAvailability::detect();
                let engine = SchedulerEngine::new(cfg.clone(), avail);
                let signals = RuntimeSignals::default();
                let eval = engine.evaluate_immediate(&signals);
                ScheddLiveState::from_evaluated(&cfg, &eval, signals, false)
            };
            if json {
                println!("{}", serde_json::to_string_pretty(&state)?);
            } else {
                println!(
                    "Profile: {} | Power: {} | SchedExt: {} (degraded={}) | Running: {}",
                    state.active_profile,
                    state.power_profile.as_str(),
                    state.effective_sched_ext.as_str(),
                    state.sched_ext_degraded,
                    state.daemon_running
                );
            }
        }
        Command::Eval {
            class,
            fullscreen,
            battery,
            processes,
            json,
        } => {
            let cfg = SchedulerConfig::load_or_default(&cfg_path)?;
            let avail = SchedExtAvailability::detect();
            let engine = SchedulerEngine::new(cfg, avail);
            let signals = RuntimeSignals {
                active_class: class,
                fullscreen,
                on_battery: battery,
                active_processes: processes,
            };
            let eval = engine.evaluate_immediate(&signals);
            if json {
                println!("{}", serde_json::to_string_pretty(&eval)?);
            } else {
                println!(
                    "{} -> power={} sched_ext={} (requested={}, degraded={})",
                    eval.profile_name,
                    eval.power_profile.as_str(),
                    eval.effective_sched_ext.as_str(),
                    eval.requested_sched_ext.as_str(),
                    eval.sched_ext_degraded
                );
            }
        }
        Command::InitConfig { force, json } => {
            let created = if cfg_path.exists() && !force {
                false
            } else {
                SchedulerConfig::default_workstation().save(&cfg_path)?;
                true
            };
            if json {
                println!(
                    "{}",
                    serde_json::to_string_pretty(&serde_json::json!({
                        "path": cfg_path,
                        "written": created,
                    }))?
                );
            } else if created {
                println!("Wrote default scheduler config to {}", cfg_path.display());
            } else {
                println!(
                    "Config already exists at {} (pass --force to overwrite)",
                    cfg_path.display()
                );
            }
        }
        Command::Override { mode, json } => {
            handle_override(&cfg_path, &state_path, &mode, json)?;
        }
        Command::Serve { poll_ms } => {
            let cfg = SchedulerConfig::load_or_default(&cfg_path)?;
            serve_loop(&cfg_path, &cfg, &state_path, poll_ms)?;
        }
    }

    Ok(())
}

fn handle_override(
    cfg_path: &std::path::Path,
    #[allow(unused_variables)] state_path: &std::path::Path,
    mode: &str,
    json: bool,
) -> Result<(), Box<dyn std::error::Error>> {
    let norm = mode.trim().to_ascii_lowercase();
    let valid = matches!(
        norm.as_str(),
        "auto"
            | "eevdf"
            | "default"
            | "scx_bpfland"
            | "bpfland"
            | "scx_lavd"
            | "lavd"
            | "scx_lavd_performance"
            | "lavd-perf"
            | "scx_lavd_powersave"
            | "lavd-power"
    );
    if !valid {
        return Err(format!(
            "unsupported override '{mode}'; expected auto|eevdf|scx_bpfland|scx_lavd|scx_lavd_performance|scx_lavd_powersave"
        )
        .into());
    }
    let mut cfg = SchedulerConfig::load_or_default(cfg_path)?;
    cfg.sched_ext_override = Some(norm.clone());
    cfg.save(cfg_path)?;
    #[cfg(target_os = "linux")]
    {
        let avail = SchedExtAvailability::detect();
        let engine = SchedulerEngine::new(cfg.clone(), avail);
        let signals = RuntimeSignals {
            active_class: String::new(),
            fullscreen: false,
            on_battery: probe_on_battery(),
            active_processes: probe_processes(),
        };
        let eval = engine.evaluate_immediate(&signals);
        apply_user_side_profile(&eval);
        let live = ScheddLiveState::from_evaluated(&cfg, &eval, signals, true);
        let _ = nuka_schedd::write_live_state(state_path, &live);
    }
    if json {
        println!(
            "{}",
            serde_json::to_string_pretty(&serde_json::json!({
                "override": norm,
                "config_path": cfg_path,
            }))?
        );
    } else {
        println!("Scheduler override set to '{norm}'");
    }
    Ok(())
}

#[cfg(target_os = "linux")]
#[allow(clippy::unnecessary_wraps)]
fn serve_loop(
    cfg_path: &std::path::Path,
    initial_cfg: &SchedulerConfig,
    state_path: &std::path::Path,
    poll_ms: u64,
) -> Result<(), Box<dyn std::error::Error>> {
    use std::sync::{Arc, Mutex};
    use std::thread;
    use std::time::{Duration, Instant};

    use nuka_schedd::write_live_state;
    use tracing::info;

    let avail = SchedExtAvailability::detect();
    let mut active_cfg = initial_cfg.clone();
    let mut last_cfg_mtime = std::fs::metadata(cfg_path).and_then(|m| m.modified()).ok();
    let mut engine = SchedulerEngine::new(active_cfg.clone(), avail);
    let shared_window = Arc::new(Mutex::new((String::new(), false)));
    spawn_hypr_listener(Arc::clone(&shared_window));

    // Apply initial baseline profile immediately on boot/login
    apply_user_side_profile(engine.current());

    let started = Instant::now();
    let sleep_dur = Duration::from_millis(poll_ms.clamp(200, 10_000));
    info!(state = %state_path.display(), "starting nuka-schedd loop");

    loop {
        // Live-reload scheduler.toml when modified by Nuka Settings or `nuka-schedd override`
        let cur_mtime = std::fs::metadata(cfg_path).and_then(|m| m.modified()).ok();
        if cur_mtime != last_cfg_mtime {
            last_cfg_mtime = cur_mtime;
            if let Ok(reloaded) = SchedulerConfig::load_or_default(cfg_path) {
                active_cfg = reloaded;
                engine.reload_config(active_cfg.clone());
            }
        }

        let (active_class, fullscreen) = shared_window
            .lock()
            .map(|g| (g.0.clone(), g.1))
            .unwrap_or_default();
        let signals = RuntimeSignals {
            active_class,
            fullscreen,
            on_battery: probe_on_battery(),
            active_processes: probe_processes(),
        };
        let now_ms = u64::try_from(started.elapsed().as_millis()).unwrap_or(u64::MAX);
        let step = engine.step(&signals, now_ms);
        if step.changed {
            info!(
                profile = %step.active.profile_name,
                power = step.active.power_profile.as_str(),
                sched_ext = step.active.effective_sched_ext.as_str(),
                "scheduler profile switched"
            );
            apply_user_side_profile(&step.active);
        }
        let live = ScheddLiveState::from_evaluated(&active_cfg, &step.active, signals, true);
        let _ = write_live_state(state_path, &live);
        thread::sleep(sleep_dur);
    }
}

#[cfg(target_os = "linux")]
fn spawn_hypr_listener(shared_window: std::sync::Arc<std::sync::Mutex<(String, bool)>>) {
    use std::io::{BufRead, BufReader};
    use std::os::unix::net::UnixStream;
    use std::thread;
    use std::time::Duration;

    thread::spawn(move || {
        loop {
            if let (Some(runtime), Some(sig)) = (
                std::env::var_os("XDG_RUNTIME_DIR"),
                std::env::var_os("HYPRLAND_INSTANCE_SIGNATURE"),
            ) {
                let sock = PathBuf::from(runtime)
                    .join("hypr")
                    .join(sig)
                    .join(".socket2.sock");
                if let Ok(stream) = UnixStream::connect(&sock) {
                    let reader = BufReader::new(stream);
                    for line in reader.lines().map_while(Result::ok) {
                        if let Some((event, data)) = line.split_once(">>") {
                            if event == "activewindow" {
                                let class =
                                    data.split_once(',').map_or(data, |(c, _)| c).to_owned();
                                if let Ok(mut guard) = shared_window.lock() {
                                    guard.0 = class;
                                }
                            } else if event == "fullscreen"
                                && let Ok(mut guard) = shared_window.lock()
                            {
                                guard.1 = data.trim() == "1";
                            }
                        }
                    }
                }
            }
            thread::sleep(Duration::from_secs(2));
        }
    });
}

#[cfg(target_os = "linux")]
fn probe_on_battery() -> bool {
    let Ok(entries) = std::fs::read_dir("/sys/class/power_supply") else {
        return false;
    };
    for entry in entries.flatten() {
        let name = entry.file_name().to_string_lossy().into_owned();
        if name.starts_with("BAT")
            && let Ok(status) = std::fs::read_to_string(entry.path().join("status"))
            && status.trim().eq_ignore_ascii_case("Discharging")
        {
            return true;
        }
    }
    false
}

#[cfg(target_os = "linux")]
fn probe_processes() -> Vec<String> {
    let mut out = Vec::new();
    let Ok(entries) = std::fs::read_dir("/proc") else {
        return out;
    };
    for entry in entries.flatten() {
        let fname = entry.file_name();
        if !fname.to_string_lossy().bytes().all(|b| b.is_ascii_digit()) {
            continue;
        }
        if let Ok(comm) = std::fs::read_to_string(entry.path().join("comm")) {
            let name = comm.trim();
            if !name.is_empty() {
                out.push(name.to_owned());
            }
        }
    }
    out
}

#[cfg(target_os = "linux")]
fn apply_user_side_profile(eval: &nuka_schedd::EvaluatedProfile) {
    use std::process::Command;

    let _ = Command::new("powerprofilesctl")
        .args(["set", eval.power_profile.as_str()])
        .status();

    // Hot-switch BPF sched_ext via `scxctl` (`scx_loader` D-Bus daemon) with zero reboot.
    // `SchedExt::Default` invokes `scxctl stop`, restoring kernel-native EEVDF + Intel HFI instantly.
    if std::path::Path::new("/sys/kernel/sched_ext").exists() {
        let _ = Command::new("scxctl")
            .args(eval.effective_sched_ext.scxctl_args())
            .status();
    }

    if let Some(blur) = eval.hypr_blur {
        let val = if blur { "true" } else { "false" };
        let _ = Command::new("hyprctl")
            .args(["keyword", "decoration:blur:enabled", val])
            .status();
    }
}

#[cfg(not(target_os = "linux"))]
fn serve_loop(
    _cfg_path: &std::path::Path,
    cfg: &SchedulerConfig,
    state_path: &std::path::Path,
    _poll_ms: u64,
) -> Result<(), Box<dyn std::error::Error>> {
    use nuka_schedd::write_live_state;

    let avail = SchedExtAvailability::detect();
    let engine = SchedulerEngine::new(cfg.clone(), avail);
    let signals = RuntimeSignals::default();
    let eval = engine.evaluate_immediate(&signals);
    let live = ScheddLiveState::from_evaluated(cfg, &eval, signals, false);
    write_live_state(state_path, &live)?;
    eprintln!(
        "nuka-schedd: live Hyprland/UPower loop is Linux-only; wrote baseline state to {} and exited cleanly.",
        state_path.display()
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
            eprintln!("nuka-schedd error: {err}");
            ExitCode::FAILURE
        }
    }
}
