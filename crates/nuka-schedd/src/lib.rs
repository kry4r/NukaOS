//! NukaOS Hyprland IPC dynamic scheduler daemon and library.
//!
//! Evaluates declarative `~/.config/nuka/scheduler.toml` profiles against active
//! Hyprland window class/fullscreen state, AC/battery status, and running local
//! LLM inference processes with anti-flap debounce hysteresis and graceful
//! `sched-ext` fallback to the kernel EEVDF scheduler.

pub mod config;
pub mod engine;

pub use config::{
    DEFAULT_DEBOUNCE_MS, GpuPerf, PowerProfile, SchedExt, SchedulerConfig, SchedulerProfile,
    default_config_path, default_state_path, glob_matches,
};
pub use engine::{
    EvaluatedProfile, RuntimeSignals, SchedExtAvailability, ScheddLiveState, SchedulerEngine,
    StepResult, read_live_state, resolve_effective_sched_ext, write_live_state,
};
