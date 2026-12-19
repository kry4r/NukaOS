use std::fs;
use std::io::Write;
use std::path::Path;
use std::time::{SystemTime, UNIX_EPOCH};

use nuka_core::{NukaError, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use tempfile::NamedTempFile;

use crate::config::{
    GpuPerf, PowerProfile, SchedExt, SchedulerConfig, SchedulerProfile, glob_matches,
};

/// Live desktop signals fed into [`SchedulerEngine`].
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct RuntimeSignals {
    pub active_class: String,
    pub fullscreen: bool,
    pub on_battery: bool,
    pub active_processes: Vec<String>,
}

/// Host `sched-ext` kernel + user-space scheduler binary capability probe.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct SchedExtAvailability {
    pub kernel_supported: bool,
    pub available_binaries: Vec<String>,
}

impl SchedExtAvailability {
    /// Probe the current host for `/sys/kernel/sched_ext` and installed `scx_*` binaries.
    #[must_use]
    pub fn detect() -> Self {
        #[cfg(target_os = "linux")]
        {
            let kernel_supported = Path::new("/sys/kernel/sched_ext").exists();
            let mut available_binaries = Vec::new();
            for bin in ["scx_lavd", "scx_bpfland"] {
                if binary_exists_in_path(bin) {
                    available_binaries.push(bin.to_owned());
                }
            }
            Self {
                kernel_supported,
                available_binaries,
            }
        }
        #[cfg(not(target_os = "linux"))]
        {
            Self {
                kernel_supported: false,
                available_binaries: Vec::new(),
            }
        }
    }

    #[must_use]
    pub fn supports(&self, sched: SchedExt) -> bool {
        match sched.binary_name() {
            None => true,
            Some(bin) => self.kernel_supported && self.available_binaries.iter().any(|b| b == bin),
        }
    }
}

/// Resolve requested `sched-ext` against host capabilities, gracefully degrading to kernel EEVDF.
#[must_use]
pub fn resolve_effective_sched_ext(
    requested: SchedExt,
    avail: &SchedExtAvailability,
) -> (SchedExt, bool, Option<String>) {
    if requested == SchedExt::Default || avail.supports(requested) {
        return (requested, false, None);
    }
    let reason = if avail.kernel_supported {
        format!(
            "scheduler binary '{}' not installed; degrading to default EEVDF",
            requested.as_str()
        )
    } else {
        format!(
            "kernel does not expose /sys/kernel/sched_ext; degrading '{}' to default EEVDF",
            requested.as_str()
        )
    };
    (SchedExt::Default, true, Some(reason))
}

/// Concrete profile decision after priority matching and `sched-ext` capability checks.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct EvaluatedProfile {
    pub profile_name: String,
    pub priority: u32,
    pub power_profile: PowerProfile,
    pub requested_sched_ext: SchedExt,
    pub effective_sched_ext: SchedExt,
    pub sched_ext_degraded: bool,
    pub degradation_note: Option<String>,
    pub gpu_perf: Option<GpuPerf>,
    pub swappiness: Option<u8>,
    pub hypr_blur: Option<bool>,
    pub refresh_rate_cap: Option<u32>,
}

/// Result of advancing [`SchedulerEngine::step`] with debounce hysteresis.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct StepResult {
    pub active: EvaluatedProfile,
    pub changed: bool,
    pub pending_profile: Option<String>,
    pub debounce_remaining_ms: u64,
}

/// Live status JSON written atomically to `$XDG_RUNTIME_DIR/nuka/schedd-state.json`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ScheddLiveState {
    pub schema_version: u32,
    pub enabled: bool,
    pub daemon_running: bool,
    pub active_profile: String,
    pub power_profile: PowerProfile,
    pub requested_sched_ext: SchedExt,
    pub effective_sched_ext: SchedExt,
    pub sched_ext_degraded: bool,
    pub degradation_note: Option<String>,
    pub gpu_perf: Option<GpuPerf>,
    pub swappiness: Option<u8>,
    pub hypr_blur: Option<bool>,
    pub refresh_rate_cap: Option<u32>,
    pub signals: RuntimeSignals,
    pub updated_at_sec: u64,
}

impl ScheddLiveState {
    #[must_use]
    pub fn from_evaluated(
        config: &SchedulerConfig,
        eval: &EvaluatedProfile,
        signals: RuntimeSignals,
        daemon_running: bool,
    ) -> Self {
        Self {
            schema_version: config.schema_version,
            enabled: config.enabled,
            daemon_running,
            active_profile: eval.profile_name.clone(),
            power_profile: eval.power_profile,
            requested_sched_ext: eval.requested_sched_ext,
            effective_sched_ext: eval.effective_sched_ext,
            sched_ext_degraded: eval.sched_ext_degraded,
            degradation_note: eval.degradation_note.clone(),
            gpu_perf: eval.gpu_perf,
            swappiness: eval.swappiness,
            hypr_blur: eval.hypr_blur,
            refresh_rate_cap: eval.refresh_rate_cap,
            signals,
            updated_at_sec: unix_now_sec(),
        }
    }
}

/// Event-driven scheduler state machine with priority evaluation and anti-flap debounce hysteresis.
#[derive(Debug, Clone)]
pub struct SchedulerEngine {
    config: SchedulerConfig,
    availability: SchedExtAvailability,
    current: EvaluatedProfile,
    pending: Option<(String, u64)>,
}

impl SchedulerEngine {
    #[must_use]
    pub fn new(config: SchedulerConfig, availability: SchedExtAvailability) -> Self {
        Self::with_initial_signals(config, availability, &RuntimeSignals::default())
    }

    /// Construct a scheduler engine seeded with real initial signals so startup does not flap.
    #[must_use]
    pub fn with_initial_signals(
        config: SchedulerConfig,
        availability: SchedExtAvailability,
        signals: &RuntimeSignals,
    ) -> Self {
        let initial = evaluate_signals(&config, &availability, signals);
        Self {
            config,
            availability,
            current: initial,
            pending: None,
        }
    }

    #[must_use]
    pub const fn config(&self) -> &SchedulerConfig {
        &self.config
    }

    #[must_use]
    pub const fn current(&self) -> &EvaluatedProfile {
        &self.current
    }

    /// Hot-reload `scheduler.toml` in-place without restarting the daemon.
    pub fn reload_config(&mut self, config: SchedulerConfig) {
        self.config = config;
        self.pending = None;
    }

    /// Evaluate the highest-priority matching profile immediately without debounce delay.
    #[must_use]
    pub fn evaluate_immediate(&self, signals: &RuntimeSignals) -> EvaluatedProfile {
        evaluate_signals(&self.config, &self.availability, signals)
    }

    /// Feed current signals at monotonic timestamp `now_ms`, applying `debounce_ms` anti-flap hysteresis.
    pub fn step(&mut self, signals: &RuntimeSignals, now_ms: u64) -> StepResult {
        let candidate = self.evaluate_immediate(signals);
        if candidate == self.current {
            self.pending = None;
            return StepResult {
                active: self.current.clone(),
                changed: false,
                pending_profile: None,
                debounce_remaining_ms: 0,
            };
        }

        // Instant bypass when the matched profile name is unchanged (manual sched_ext override
        // or live-reloaded parameter edit such as `hypr_blur`, `power_profile`, `gpu_perf`).
        if candidate.profile_name == self.current.profile_name {
            self.current = candidate;
            self.pending = None;
            return StepResult {
                active: self.current.clone(),
                changed: true,
                pending_profile: None,
                debounce_remaining_ms: 0,
            };
        }

        if self.config.debounce_ms == 0 {
            self.current = candidate;
            self.pending = None;
            return StepResult {
                active: self.current.clone(),
                changed: true,
                pending_profile: None,
                debounce_remaining_ms: 0,
            };
        }

        match &self.pending {
            Some((pending_name, since_ms)) if *pending_name == candidate.profile_name => {
                let elapsed = now_ms.saturating_sub(*since_ms);
                if elapsed >= self.config.debounce_ms {
                    self.current = candidate;
                    self.pending = None;
                    StepResult {
                        active: self.current.clone(),
                        changed: true,
                        pending_profile: None,
                        debounce_remaining_ms: 0,
                    }
                } else {
                    StepResult {
                        active: self.current.clone(),
                        changed: false,
                        pending_profile: Some(candidate.profile_name),
                        debounce_remaining_ms: self.config.debounce_ms - elapsed,
                    }
                }
            }
            _ => {
                let pending_name = candidate.profile_name;
                self.pending = Some((pending_name.clone(), now_ms));
                StepResult {
                    active: self.current.clone(),
                    changed: false,
                    pending_profile: Some(pending_name),
                    debounce_remaining_ms: self.config.debounce_ms,
                }
            }
        }
    }
}

fn evaluate_signals(
    config: &SchedulerConfig,
    avail: &SchedExtAvailability,
    signals: &RuntimeSignals,
) -> EvaluatedProfile {
    if !config.enabled {
        return EvaluatedProfile {
            profile_name: "disabled".into(),
            priority: 0,
            power_profile: PowerProfile::Balanced,
            requested_sched_ext: SchedExt::Default,
            effective_sched_ext: SchedExt::Default,
            sched_ext_degraded: false,
            degradation_note: None,
            gpu_perf: Some(GpuPerf::Auto),
            swappiness: None,
            hypr_blur: None,
            refresh_rate_cap: None,
        };
    }

    let matched = config
        .profiles
        .iter()
        .filter(|p| profile_matches(p, signals))
        .max_by_key(|p| p.priority);

    let manual_override = config
        .sched_ext_override
        .as_deref()
        .and_then(SchedExt::parse_override);

    if let Some(p) = matched {
        let target_sched = manual_override.unwrap_or(p.sched_ext);
        let (effective_sched_ext, sched_ext_degraded, degradation_note) =
            resolve_effective_sched_ext(target_sched, avail);
        EvaluatedProfile {
            profile_name: p.name.clone(),
            priority: p.priority,
            power_profile: p.power_profile,
            requested_sched_ext: target_sched,
            effective_sched_ext,
            sched_ext_degraded,
            degradation_note,
            gpu_perf: p.gpu_perf,
            swappiness: p.swappiness,
            hypr_blur: p.hypr_blur,
            refresh_rate_cap: p.refresh_rate_cap,
        }
    } else {
        let target_sched = manual_override.unwrap_or(SchedExt::Default);
        let (effective_sched_ext, sched_ext_degraded, degradation_note) =
            resolve_effective_sched_ext(target_sched, avail);
        EvaluatedProfile {
            profile_name: "ac-desktop-dev".into(),
            priority: 0,
            power_profile: PowerProfile::Balanced,
            requested_sched_ext: target_sched,
            effective_sched_ext,
            sched_ext_degraded,
            degradation_note,
            gpu_perf: Some(GpuPerf::Auto),
            swappiness: None,
            hypr_blur: Some(true),
            refresh_rate_cap: None,
        }
    }
}

fn profile_matches(profile: &SchedulerProfile, signals: &RuntimeSignals) -> bool {
    if let Some(expected_fs) = profile.match_fullscreen
        && signals.fullscreen != expected_fs
    {
        return false;
    }
    if let Some(expected_bat) = profile.on_battery
        && signals.on_battery != expected_bat
    {
        return false;
    }
    if !profile.match_classes.is_empty()
        && !profile
            .match_classes
            .iter()
            .any(|pat| glob_matches(pat, &signals.active_class))
    {
        return false;
    }
    if !profile.match_processes.is_empty()
        && !profile.match_processes.iter().any(|pat| {
            signals
                .active_processes
                .iter()
                .any(|proc_name| glob_matches(pat, proc_name))
        })
    {
        return false;
    }
    true
}

/// Atomically persist live scheduler state JSON for Quickshell Control Center and `nuka-mcp`.
pub fn write_live_state(path: &Path, state: &ScheddLiveState) -> NukaResult<()> {
    let parent = path
        .parent()
        .filter(|p| !p.as_os_str().is_empty())
        .unwrap_or_else(|| Path::new("."));
    fs::create_dir_all(parent)?;
    let bytes = serde_json::to_vec_pretty(state)?;
    let mut tmp = NamedTempFile::new_in(parent)?;
    tmp.write_all(&bytes)?;
    tmp.persist(path)
        .map_err(|e| NukaError::Io(format!("persist schedd-state.json: {}", e.error)))?;
    Ok(())
}

/// Read live scheduler state JSON if present on disk.
///
/// Empty or legacy/incompatible placeholder state files (e.g. `{}`) are treated as absent so
/// callers cleanly fall back to live default evaluation instead of failing.
pub fn read_live_state(path: &Path) -> NukaResult<Option<ScheddLiveState>> {
    if !path.is_file() {
        return Ok(None);
    }
    let raw = fs::read_to_string(path)?;
    let trimmed = raw.trim();
    if trimmed.is_empty() || trimmed == "{}" {
        return Ok(None);
    }
    Ok(serde_json::from_str(trimmed).ok())
}

#[cfg(target_os = "linux")]
fn binary_exists_in_path(name: &str) -> bool {
    if Path::new("/usr/bin").join(name).is_file() {
        return true;
    }
    std::env::var_os("PATH")
        .is_some_and(|paths| std::env::split_paths(&paths).any(|dir| dir.join(name).is_file()))
}

fn unix_now_sec() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_or(0, |d| d.as_secs())
}

#[cfg(test)]
mod tests {
    use tempfile::tempdir;

    use super::*;

    fn full_scx_avail() -> SchedExtAvailability {
        SchedExtAvailability {
            kernel_supported: true,
            available_binaries: vec!["scx_lavd".into(), "scx_bpfland".into()],
        }
    }

    #[test]
    fn selects_gaming_vs_local_llm_vs_battery_by_priority_and_degrades_scx_cleanly() {
        let cfg = SchedulerConfig::default_workstation();
        let engine_scx = SchedulerEngine::new(cfg.clone(), full_scx_avail());

        // Fullscreen Steam game wins over local-llm and battery-mobile (priority 100 > 90 > 50)
        let gaming = engine_scx.evaluate_immediate(&RuntimeSignals {
            active_class: "steam_app_1091500".into(),
            fullscreen: true,
            on_battery: true,
            active_processes: vec!["ollama".into()],
        });
        assert_eq!(gaming.profile_name, "gaming-render");
        assert_eq!(gaming.power_profile, PowerProfile::Performance);
        assert_eq!(gaming.effective_sched_ext, SchedExt::ScxLavdPerformance);
        assert_eq!(
            gaming.effective_sched_ext.scxctl_args(),
            &["switch", "--sched", "lavd", "--mode", "gaming"]
        );
        assert!(!gaming.sched_ext_degraded);
        assert_eq!(gaming.hypr_blur, Some(false));

        // Local LLM process beats battery-mobile (priority 90 > 50)
        let llm = engine_scx.evaluate_immediate(&RuntimeSignals {
            active_class: "zen-browser".into(),
            fullscreen: false,
            on_battery: true,
            active_processes: vec!["llama-server".into()],
        });
        assert_eq!(llm.profile_name, "local-llm");
        assert_eq!(llm.power_profile, PowerProfile::Performance);
        assert_eq!(llm.effective_sched_ext, SchedExt::ScxBpfland);
        assert_eq!(llm.swappiness, Some(10));

        // Battery mobile work selects scx_lavd --powersave
        let battery = engine_scx.evaluate_immediate(&RuntimeSignals {
            active_class: "zen-browser".into(),
            fullscreen: false,
            on_battery: true,
            active_processes: Vec::new(),
        });
        assert_eq!(battery.profile_name, "battery-mobile");
        assert_eq!(battery.power_profile, PowerProfile::PowerSaver);
        assert_eq!(battery.effective_sched_ext, SchedExt::ScxLavdPowersave);
        assert_eq!(
            battery.effective_sched_ext.scxctl_args(),
            &["switch", "--sched", "lavd", "--mode", "powersave"]
        );
        assert_eq!(battery.refresh_rate_cap, Some(60));

        // AC compiling / daily desktop selects scx_bpfland
        let ac_dev = engine_scx.evaluate_immediate(&RuntimeSignals {
            active_class: "ghostty".into(),
            fullscreen: false,
            on_battery: false,
            active_processes: Vec::new(),
        });
        assert_eq!(ac_dev.profile_name, "ac-desktop-dev");
        assert_eq!(ac_dev.power_profile, PowerProfile::Balanced);
        assert_eq!(ac_dev.effective_sched_ext, SchedExt::ScxBpfland);

        // One-click instant EEVDF + Intel Thread Director/HFI fallback override
        let mut eevdf_cfg = cfg.clone();
        eevdf_cfg.sched_ext_override = Some("eevdf".into());
        let engine_eevdf = SchedulerEngine::new(eevdf_cfg, full_scx_avail());
        let fallback = engine_eevdf.evaluate_immediate(&RuntimeSignals {
            active_class: "zen-browser".into(),
            fullscreen: false,
            on_battery: true,
            active_processes: Vec::new(),
        });
        assert_eq!(fallback.profile_name, "battery-mobile");
        assert_eq!(fallback.effective_sched_ext, SchedExt::Default);
        assert_eq!(fallback.effective_sched_ext.scxctl_args(), &["stop"]);
        assert!(!fallback.sched_ext_degraded);

        // Graceful degradation when kernel lacks sched-ext
        let engine_no_scx = SchedulerEngine::new(cfg, SchedExtAvailability::default());
        let degraded = engine_no_scx.evaluate_immediate(&RuntimeSignals {
            active_class: "gamescope".into(),
            fullscreen: true,
            on_battery: false,
            active_processes: Vec::new(),
        });
        assert_eq!(degraded.profile_name, "gaming-render");
        assert_eq!(degraded.requested_sched_ext, SchedExt::ScxLavdPerformance);
        assert_eq!(degraded.effective_sched_ext, SchedExt::Default);
        assert!(degraded.sched_ext_degraded);
        assert!(degraded.degradation_note.is_some());
    }

    #[test]
    fn enforces_debounce_hysteresis_against_rapid_alt_tab_flapping() {
        let cfg = SchedulerConfig::default_workstation();
        let mut engine = SchedulerEngine::new(cfg, full_scx_avail());
        assert_eq!(engine.current().profile_name, "ac-desktop-dev");

        let game_sig = RuntimeSignals {
            active_class: "steam_app_730".into(),
            fullscreen: true,
            on_battery: false,
            active_processes: Vec::new(),
        };
        let desk_sig = RuntimeSignals {
            active_class: "ghostty".into(),
            fullscreen: false,
            on_battery: false,
            active_processes: Vec::new(),
        };

        // At t=1000ms: candidate detected, starts 800ms debounce timer
        let s1 = engine.step(&game_sig, 1000);
        assert!(!s1.changed);
        assert_eq!(s1.active.profile_name, "ac-desktop-dev");
        assert_eq!(s1.pending_profile.as_deref(), Some("gaming-render"));
        assert_eq!(s1.debounce_remaining_ms, 800);

        // At t=1400ms: still within debounce window
        let s2 = engine.step(&game_sig, 1400);
        assert!(!s2.changed);
        assert_eq!(s2.debounce_remaining_ms, 400);

        // User Alt+Tabs back to terminal at t=1500ms -> cancels pending flap!
        let s3 = engine.step(&desk_sig, 1500);
        assert!(!s3.changed);
        assert!(s3.pending_profile.is_none());
        assert_eq!(engine.current().profile_name, "ac-desktop-dev");

        // Sustained game focus from t=2000ms to t=2800ms -> commits transition!
        let _ = engine.step(&game_sig, 2000);
        let s4 = engine.step(&game_sig, 2800);
        assert!(s4.changed);
        assert_eq!(s4.active.profile_name, "gaming-render");
        assert!(s4.pending_profile.is_none());
    }

    #[test]
    fn persists_and_reads_live_state_json() {
        let dir = tempdir().expect("tempdir");
        let path = dir.path().join("schedd-state.json");
        let cfg = SchedulerConfig::default_workstation();
        let engine = SchedulerEngine::new(cfg.clone(), SchedExtAvailability::default());
        let sig = RuntimeSignals {
            active_class: "ollama".into(),
            fullscreen: false,
            on_battery: false,
            active_processes: vec!["ollama".into()],
        };
        let eval = engine.evaluate_immediate(&sig);
        let state = ScheddLiveState::from_evaluated(&cfg, &eval, sig, true);
        write_live_state(&path, &state).expect("write state");

        let read = read_live_state(&path)
            .expect("read state")
            .expect("state present");
        assert_eq!(read.active_profile, "local-llm");
        assert!(read.sched_ext_degraded);
        assert_eq!(read.effective_sched_ext, SchedExt::Default);
    }

    #[test]
    fn initial_signals_and_same_profile_hot_reload_apply_without_flap() {
        let mut cfg = SchedulerConfig::default_workstation();
        let bat_sig = RuntimeSignals {
            active_class: String::new(),
            fullscreen: false,
            on_battery: true,
            active_processes: Vec::new(),
        };
        let mut engine = SchedulerEngine::with_initial_signals(
            cfg.clone(),
            SchedExtAvailability::default(),
            &bat_sig,
        );
        assert_eq!(engine.current().profile_name, "battery-mobile");
        assert!(!engine.step(&bat_sig, 0).changed);

        // Toggle hypr_blur in battery-mobile and reload config: must commit immediately without debounce.
        let bat_profile = cfg
            .profiles
            .iter_mut()
            .find(|p| p.name == "battery-mobile")
            .expect("battery-mobile profile");
        let toggled = Some(!bat_profile.hypr_blur.unwrap_or(false));
        bat_profile.hypr_blur = toggled;
        engine.reload_config(cfg);

        let res = engine.step(&bat_sig, 100);
        assert!(res.changed);
        assert_eq!(res.active.profile_name, "battery-mobile");
        assert_eq!(res.active.hypr_blur, toggled);
    }
}
