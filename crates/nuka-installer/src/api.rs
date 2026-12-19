use std::io::{self, Write};
use std::path::{Path, PathBuf};

use clap::Subcommand;
use nuka_core::{
    HardwareOptimization, QuirksRegistry, recommend_hardware_optimizations, resolve_hardware_plan,
    resolve_hardware_plan_with_optimizations,
};
use nuka_install_core::{
    InstallPlan, build_execution_plan, canonical_btrfs_subvolumes, execute_plan, run_preflight,
};
use serde::Serialize;

#[derive(Debug, Subcommand)]
pub enum ApiCommand {
    /// Emit host preflight, candidate disks, live hardware probe, quirks, and resolved plan as JSON
    Preflight,
    /// Re-resolve dynamic hardware plan with enabled quirk IDs and optional hardware optimization IDs
    ResolveHardware {
        #[arg(long, default_value = "", default_missing_value = "", num_args = 0..=1)]
        quirks_enabled: String,
        /// Comma-separated list of enabled optimization pack IDs (requires `--optimizations-explicit` to override defaults)
        #[arg(long, default_value = "", default_missing_value = "", num_args = 0..=1)]
        optimizations_enabled: String,
        /// When set, applies strictly `--optimizations-enabled` (allowing the user to opt out of all packs)
        #[arg(long, default_value_t = false)]
        optimizations_explicit: bool,
    },
    /// Validate an `InstallPlan` JSON file and return stage count or error
    ValidatePlan {
        #[arg(long)]
        plan_file: PathBuf,
    },
    /// Execute an `InstallPlan` JSON file and stream NDJSON progress events to stdout
    Execute {
        #[arg(long)]
        plan_file: PathBuf,
    },
}

#[derive(Serialize)]
struct PreflightPayload {
    preflight: nuka_install_core::SystemPreflight,
    quirks: QuirksRegistry,
    optimizations: Vec<HardwareOptimization>,
    cpu_generation_label: &'static str,
    hardware_plan: nuka_core::HardwarePlan,
    subvolumes: [nuka_install_core::BtrfsSubvolumeSpec; 5],
}

#[derive(Serialize)]
struct ValidatePayload {
    ok: bool,
    stage_count: usize,
    error: Option<String>,
}

#[derive(Serialize)]
struct StreamEvent<'a> {
    #[serde(rename = "type")]
    kind: &'a str,
    stage_index: usize,
    total_stages: usize,
    stage_title: &'a str,
    percent: u16,
    message: &'a str,
}

#[derive(Serialize)]
struct StreamResult {
    #[serde(rename = "type")]
    kind: &'static str,
    ok: bool,
    dry_run: bool,
    stages_completed: usize,
    error: Option<String>,
}

pub fn run_api(cmd: ApiCommand, quirks: &QuirksRegistry) -> Result<(), String> {
    match cmd {
        ApiCommand::Preflight => {
            let preflight = run_preflight();
            let enabled: Vec<&str> = quirks
                .quirks
                .iter()
                .filter(|q| q.enabled_by_default)
                .map(|q| q.id.as_str())
                .collect();
            let hardware_plan = resolve_hardware_plan(&preflight.hardware, quirks, &enabled);
            let optimizations = recommend_hardware_optimizations(&preflight.hardware);
            let cpu_generation_label = preflight.hardware.cpu_generation().display_name();
            let payload = PreflightPayload {
                preflight,
                quirks: quirks.clone(),
                optimizations,
                cpu_generation_label,
                hardware_plan,
                subvolumes: canonical_btrfs_subvolumes(),
            };
            let out = serde_json::to_string_pretty(&payload).map_err(|e| e.to_string())?;
            println!("{out}");
            Ok(())
        }
        ApiCommand::ResolveHardware {
            quirks_enabled,
            optimizations_enabled,
            optimizations_explicit,
        } => {
            let preflight = run_preflight();
            let enabled: Vec<&str> = quirks_enabled
                .split(',')
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .collect();
            let opt_ids: Vec<&str> = optimizations_enabled
                .split(',')
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .collect();
            let opt_slice = if optimizations_explicit {
                Some(opt_ids.as_slice())
            } else {
                None
            };
            let hardware_plan = resolve_hardware_plan_with_optimizations(
                &preflight.hardware,
                quirks,
                &enabled,
                opt_slice,
            );
            let out = serde_json::to_string_pretty(&hardware_plan).map_err(|e| e.to_string())?;
            println!("{out}");
            Ok(())
        }
        ApiCommand::ValidatePlan { plan_file } => {
            let plan = read_plan(&plan_file)?;
            let payload = match build_execution_plan(&plan) {
                Ok(stages) => ValidatePayload {
                    ok: true,
                    stage_count: stages.len(),
                    error: None,
                },
                Err(err) => ValidatePayload {
                    ok: false,
                    stage_count: 0,
                    error: Some(err.to_string()),
                },
            };
            let out = serde_json::to_string_pretty(&payload).map_err(|e| e.to_string())?;
            println!("{out}");
            if payload.ok {
                Ok(())
            } else {
                Err(payload.error.unwrap_or_default())
            }
        }
        ApiCommand::Execute { plan_file } => stream_execute(&plan_file),
    }
}

fn stream_execute(plan_file: &Path) -> Result<(), String> {
    let plan = read_plan(plan_file)?;
    let mut stdout = io::stdout();
    let mut last_stage_seen = 0usize;
    let exec_res = execute_plan(&plan, |ev| {
        last_stage_seen = last_stage_seen.max(ev.stage_index);
        let pct = u16::try_from((ev.stage_index * 100) / ev.total_stages.max(1)).unwrap_or(100);
        let line = StreamEvent {
            kind: "event",
            stage_index: ev.stage_index,
            total_stages: ev.total_stages,
            stage_title: ev.stage.title(),
            percent: pct,
            message: &ev.message,
        };
        if let Ok(raw) = serde_json::to_string(&line) {
            let _ = writeln!(stdout, "{raw}");
            let _ = stdout.flush();
        }
    });

    match exec_res {
        Ok(report) => {
            let done = StreamResult {
                kind: "result",
                ok: true,
                dry_run: report.dry_run,
                stages_completed: report.stages_completed,
                error: None,
            };
            if let Ok(raw) = serde_json::to_string(&done) {
                let _ = writeln!(stdout, "{raw}");
                let _ = stdout.flush();
            }
            Ok(())
        }
        Err(err) => {
            let done = StreamResult {
                kind: "result",
                ok: false,
                dry_run: plan.dry_run,
                stages_completed: last_stage_seen.saturating_sub(1),
                error: Some(err.to_string()),
            };
            if let Ok(raw) = serde_json::to_string(&done) {
                let _ = writeln!(stdout, "{raw}");
                let _ = stdout.flush();
            }
            Err(err.to_string())
        }
    }
}

fn read_plan(path: &Path) -> Result<InstallPlan, String> {
    let raw = std::fs::read_to_string(path)
        .map_err(|e| format!("failed to read plan '{}': {e}", path.display()))?;
    serde_json::from_str(&raw).map_err(|e| format!("invalid InstallPlan JSON: {e}"))
}
