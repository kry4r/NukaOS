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
        let existing = read_live_state(state_path).ok().flatten();
        let avail = SchedExtAvailability::detect();
        let engine = SchedulerEngine::new(cfg.clone(), avail);
        let signals = existing.as_ref().map_or_else(
            || RuntimeSignals {
                active_class: String::new(),
                fullscreen: false,
                on_battery: probe_on_battery(),
                active_processes: probe_processes(),
            },
            |prev| prev.signals.clone(),
        );
        let daemon_running = existing.as_ref().is_some_and(|prev| prev.daemon_running);
        let eval = engine.evaluate_immediate(&signals);
        apply_user_side_profile(&eval, is_vm_or_sw_renderer());
        let live = ScheddLiveState::from_evaluated(&cfg, &eval, signals, daemon_running);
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
    let is_vm_sw = is_vm_or_sw_renderer();
    let mut active_cfg = initial_cfg.clone();
    let mut last_cfg_mtime = std::fs::metadata(cfg_path).and_then(|m| m.modified()).ok();
    // Probe real initial signals (battery + running processes) before applying baseline profile
    let init_signals = RuntimeSignals {
        active_class: String::new(),
        fullscreen: false,
        on_battery: probe_on_battery(),
        active_processes: probe_processes(),
    };
    let mut engine =
        SchedulerEngine::with_initial_signals(active_cfg.clone(), avail, &init_signals);
    let init_eval = engine.current().clone();
    let shared_window = Arc::new(Mutex::new((String::new(), false)));
    spawn_hypr_listener(Arc::clone(&shared_window));
    apply_user_side_profile(&init_eval, is_vm_sw);
    let mut last_persisted_key = (
        init_eval.profile_name.clone(),
        init_eval.power_profile,
        init_eval.effective_sched_ext,
        init_eval.sched_ext_degraded,
        init_signals.on_battery,
        init_signals.fullscreen,
        init_signals.active_class.clone(),
        active_cfg.enabled,
    );
    let init_live = ScheddLiveState::from_evaluated(&active_cfg, &init_eval, init_signals, true);
    let _ = write_live_state(state_path, &init_live);

    let started = Instant::now();
    let mut last_write = Instant::now();
    let sleep_dur = Duration::from_millis(poll_ms.clamp(200, 10_000));
    info!(state = %state_path.display(), vm_sw = is_vm_sw, "starting nuka-schedd loop");

    loop {
        // Live-reload scheduler.toml when modified by Nuka Settings or `nuka-schedd override`
        let cur_mtime = std::fs::metadata(cfg_path).and_then(|m| m.modified()).ok();
        let mut config_reloaded = false;
        if cur_mtime != last_cfg_mtime {
            last_cfg_mtime = cur_mtime;
            if let Ok(reloaded) = SchedulerConfig::load_or_default(cfg_path) {
                active_cfg = reloaded;
                engine.reload_config(active_cfg.clone());
                config_reloaded = true;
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
            apply_user_side_profile(&step.active, is_vm_sw);
        }
        let state_key = (
            step.active.profile_name.clone(),
            step.active.power_profile,
            step.active.effective_sched_ext,
            step.active.sched_ext_degraded,
            signals.on_battery,
            signals.fullscreen,
            signals.active_class.clone(),
            active_cfg.enabled,
        );
        if step.changed
            || config_reloaded
            || state_key != last_persisted_key
            || last_write.elapsed() >= Duration::from_secs(30)
        {
            last_persisted_key = state_key;
            last_write = Instant::now();
            let live = ScheddLiveState::from_evaluated(&active_cfg, &step.active, signals, true);
            let _ = write_live_state(state_path, &live);
        }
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
                    let mut reader = BufReader::new(stream);
                    let mut raw = Vec::new();
                    loop {
                        raw.clear();
                        match reader.read_until(b'\n', &mut raw) {
                            Ok(0) | Err(_) => break,
                            Ok(_) => {}
                        }
                        let line = String::from_utf8_lossy(&raw);
                        let line = line.trim_end_matches(['\r', '\n']);
                        if let Some((event, data)) = line.split_once(">>") {
                            if event == "activewindow" {
                                let class =
                                    data.split_once(',').map_or(data, |(c, _)| c).to_owned();
                                if let Ok(mut guard) = shared_window.lock() {
                                    if guard.0 != class {
                                        // Avoid carrying a stale fullscreen bit across different windows
                                        guard.1 = false;
                                    }
                                    guard.0 = class;
                                }
                            } else if event == "workspace" || event == "workspacev2" {
                                if let Ok(mut guard) = shared_window.lock() {
                                    guard.1 = false;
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
        let path = entry.path();
        let is_battery = std::fs::read_to_string(path.join("type"))
            .is_ok_and(|t| t.trim().eq_ignore_ascii_case("Battery"))
            || entry.file_name().to_string_lossy().starts_with("BAT");
        if is_battery
            && let Ok(status) = std::fs::read_to_string(path.join("status"))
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
        let proc_dir = entry.path();
        let mut comm_name = String::new();
        if let Ok(comm) = std::fs::read_to_string(proc_dir.join("comm")) {
            let name = comm.trim();
            if !name.is_empty() {
                name.clone_into(&mut comm_name);
                out.push(comm_name.clone());
            }
        }
        // Python-hosted LLM servers (`vllm`, `comfyui`) report `comm == "python3"`; inspect argv[0..3].
        if comm_name.starts_with("python")
            && let Ok(raw_cmd) = std::fs::read(proc_dir.join("cmdline"))
        {
            for arg in raw_cmd.split(|b| *b == 0).take(4) {
                if arg.is_empty() {
                    continue;
                }
                let s = String::from_utf8_lossy(arg);
                if let Some(base) = std::path::Path::new(s.as_ref())
                    .file_name()
                    .and_then(|n| n.to_str())
                    && !base.is_empty()
                    && base != comm_name
                {
                    out.push(base.to_owned());
                }
            }
        }
    }
    out
}

#[cfg(target_os = "linux")]
fn is_vm_or_sw_renderer() -> bool {
    if std::env::var("LIBGL_ALWAYS_SOFTWARE").ok().as_deref() == Some("1")
        || std::env::var("WLR_RENDERER_ALLOW_SOFTWARE").ok().as_deref() == Some("1")
        || std::env::var("NUKA_VM_MODE").ok().as_deref() == Some("1")
    {
        return true;
    }
    let vendor = std::fs::read_to_string("/sys/class/dmi/id/sys_vendor").unwrap_or_default();
    let product = std::fs::read_to_string("/sys/class/dmi/id/product_name").unwrap_or_default();
    let hay = format!("{vendor} {product}").to_ascii_lowercase();
    [
        "vmware",
        "qemu",
        "kvm",
        "virtualbox",
        "innotek",
        "bochs",
        "xen",
        "parallels",
        "hyper-v",
    ]
    .iter()
    .any(|m| hay.contains(m))
}

#[cfg(target_os = "linux")]
fn apply_user_side_profile(eval: &nuka_schedd::EvaluatedProfile, is_vm_sw: bool) {
    use std::process::{Command, Stdio};

    let _ = Command::new("powerprofilesctl")
        .args(["set", eval.power_profile.as_str()])
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status();

    // Hot-switch BPF sched_ext via `scxctl` (`scx_loader` D-Bus daemon) with zero reboot.
    // If `scxctl switch` fails (e.g. no BPF scheduler currently active), fall back to `scxctl start`.
    if std::path::Path::new("/sys/kernel/sched_ext").exists() {
        let switched = Command::new("scxctl")
            .args(eval.effective_sched_ext.scxctl_args())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .status()
            .is_ok_and(|s| s.success());
        if !switched && let Some(start_args) = eval.effective_sched_ext.scxctl_start_args() {
            let _ = Command::new("scxctl")
                .args(start_args)
                .stdout(Stdio::null())
                .stderr(Stdio::null())
                .status();
        }
    }

    // Never re-enable blur under VM / software rendering (causes severe llvmpipe frame stalls).
    if let Some(blur) = eval.hypr_blur
        && !(is_vm_sw && blur)
    {
        let val = if blur { "true" } else { "false" };
        let lua_expr = format!("hl.config({{ decoration = {{ blur = {{ enabled = {val} }} }} }})");
        let _ = Command::new("hyprctl")
            .args(["eval", &lua_expr])
            .stdout(Stdio::null())
            .stderr(Stdio::null())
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
