use std::fs;
use std::io::Write;
use std::path::{Path, PathBuf};

use nuka_core::{NukaError, NukaPaths, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use tempfile::NamedTempFile;

/// Default anti-flap hysteresis debounce window in milliseconds.
pub const DEFAULT_DEBOUNCE_MS: u64 = 800;

/// Target `power-profiles-daemon` profile.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "kebab-case")]
pub enum PowerProfile {
    Performance,
    #[default]
    Balanced,
    PowerSaver,
}

impl PowerProfile {
    #[must_use]
    pub const fn as_str(self) -> &'static str {
        match self {
            Self::Performance => "performance",
            Self::Balanced => "balanced",
            Self::PowerSaver => "power-saver",
        }
    }
}

/// Target Linux `sched-ext` BPF scheduler (gracefully degrades to `Default` / kernel native EEVDF + Intel HFI).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum SchedExt {
    #[default]
    #[serde(alias = "eevdf")]
    Default,
    #[serde(alias = "scx_lavd_autopower")]
    ScxLavd,
    ScxLavdPerformance,
    ScxLavdPowersave,
    ScxBpfland,
}

impl SchedExt {
    #[must_use]
    pub const fn as_str(self) -> &'static str {
        match self {
            Self::Default => "default",
            Self::ScxLavd => "scx_lavd",
            Self::ScxLavdPerformance => "scx_lavd_performance",
            Self::ScxLavdPowersave => "scx_lavd_powersave",
            Self::ScxBpfland => "scx_bpfland",
        }
    }

    #[must_use]
    pub const fn binary_name(self) -> Option<&'static str> {
        match self {
            Self::Default => None,
            Self::ScxLavd | Self::ScxLavdPerformance | Self::ScxLavdPowersave => Some("scx_lavd"),
            Self::ScxBpfland => Some("scx_bpfland"),
        }
    }

    /// Exact `scxctl` hot-switch arguments for zero-reboot scheduler switching (or `stop` for native EEVDF).
    #[must_use]
    pub const fn scxctl_args(self) -> &'static [&'static str] {
        match self {
            Self::Default => &["stop"],
            Self::ScxBpfland => &["switch", "--sched", "bpfland"],
            Self::ScxLavd => &["switch", "--sched", "lavd", "--mode", "auto"],
            Self::ScxLavdPerformance => &["switch", "--sched", "lavd", "--mode", "gaming"],
            Self::ScxLavdPowersave => &["switch", "--sched", "lavd", "--mode", "powersave"],
        }
    }

    /// Fallback `scxctl start` arguments used when `scx_loader` has no active BPF scheduler yet.
    #[must_use]
    pub const fn scxctl_start_args(self) -> Option<&'static [&'static str]> {
        match self {
            Self::Default => None,
            Self::ScxBpfland => Some(&["start", "--sched", "bpfland"]),
            Self::ScxLavd => Some(&["start", "--sched", "lavd", "--mode", "auto"]),
            Self::ScxLavdPerformance => Some(&["start", "--sched", "lavd", "--mode", "gaming"]),
            Self::ScxLavdPowersave => Some(&["start", "--sched", "lavd", "--mode", "powersave"]),
        }
    }

    /// Parse a user-facing override token (`auto` -> `None`, `eevdf`/`default` -> `Some(Default)`, etc.).
    #[must_use]
    pub fn parse_override(raw: &str) -> Option<Self> {
        match raw.trim().to_ascii_lowercase().as_str() {
            "default" | "eevdf" => Some(Self::Default),
            "scx_bpfland" | "bpfland" => Some(Self::ScxBpfland),
            "scx_lavd" | "lavd" | "scx_lavd_autopower" => Some(Self::ScxLavd),
            "scx_lavd_performance" | "lavd-perf" | "lavd_perf" => Some(Self::ScxLavdPerformance),
            "scx_lavd_powersave" | "lavd-power" | "lavd_power" => Some(Self::ScxLavdPowersave),
            _ => None,
        }
    }
}

/// Optional GPU DPM / boost hint.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "kebab-case")]
pub enum GpuPerf {
    Auto,
    High,
    Low,
}

/// Single declarative scheduling profile entry in `~/.config/nuka/scheduler.toml`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct SchedulerProfile {
    pub name: String,
    #[serde(default)]
    pub priority: u32,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub match_fullscreen: Option<bool>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub on_battery: Option<bool>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub match_classes: Vec<String>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub match_processes: Vec<String>,
    #[serde(default)]
    pub power_profile: PowerProfile,
    #[serde(default)]
    pub sched_ext: SchedExt,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub gpu_perf: Option<GpuPerf>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub swappiness: Option<u8>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub hypr_blur: Option<bool>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub refresh_rate_cap: Option<u32>,
}

/// Root declarative configuration loaded from `~/.config/nuka/scheduler.toml`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct SchedulerConfig {
    #[serde(default = "default_schema_version")]
    pub schema_version: u32,
    #[serde(default = "default_enabled")]
    pub enabled: bool,
    #[serde(default = "default_debounce_ms")]
    pub debounce_ms: u64,
    /// Optional manual scheduler override (`"auto"` = scene-driven, `"eevdf"` = instant kernel EEVDF + Intel HFI fallback).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub sched_ext_override: Option<String>,
    #[serde(default)]
    pub profiles: Vec<SchedulerProfile>,
}

impl Default for SchedulerConfig {
    fn default() -> Self {
        Self::default_workstation()
    }
}

impl SchedulerConfig {
    /// Built-in NukaOS workstation default profiles tuned for Lunar Lake / Panther Lake / AMD Zen:
    /// - Fullscreen gaming / 3D render -> `scx_lavd --performance`
    /// - Local LLM inference           -> `scx_bpfland`
    /// - Battery mobile work           -> `scx_lavd --powersave`
    /// - AC desktop / compiling        -> `scx_bpfland`
    ///
    /// Supports instant 1-click fallback to kernel native EEVDF + Intel Thread Director/HFI via `sched_ext_override = "eevdf"`.
    #[must_use]
    pub fn default_workstation() -> Self {
        Self {
            schema_version: 1,
            enabled: true,
            debounce_ms: DEFAULT_DEBOUNCE_MS,
            sched_ext_override: Some("auto".into()),
            profiles: vec![
                SchedulerProfile {
                    name: "gaming-render".into(),
                    priority: 100,
                    match_fullscreen: Some(true),
                    on_battery: None,
                    match_classes: vec![
                        "steam_app_*".into(),
                        "gamescope".into(),
                        "lutris".into(),
                        "heroic".into(),
                        "*.exe".into(),
                        "cs2".into(),
                        "dota2".into(),
                        "Minecraft*".into(),
                        "rpcs3".into(),
                        "ryujinx".into(),
                        "dolphin-emu".into(),
                        "retroarch".into(),
                        "blender".into(),
                        "obs".into(),
                        "godot*".into(),
                    ],
                    match_processes: Vec::new(),
                    power_profile: PowerProfile::Performance,
                    sched_ext: SchedExt::ScxLavdPerformance,
                    gpu_perf: Some(GpuPerf::High),
                    swappiness: None,
                    hypr_blur: Some(false),
                    refresh_rate_cap: None,
                },
                SchedulerProfile {
                    name: "local-llm".into(),
                    priority: 90,
                    match_fullscreen: None,
                    on_battery: None,
                    match_classes: Vec::new(),
                    match_processes: vec![
                        "ollama".into(),
                        "llama-server".into(),
                        "vllm".into(),
                        "comfyui".into(),
                    ],
                    power_profile: PowerProfile::Performance,
                    sched_ext: SchedExt::ScxBpfland,
                    gpu_perf: Some(GpuPerf::High),
                    swappiness: Some(10),
                    hypr_blur: None,
                    refresh_rate_cap: None,
                },
                SchedulerProfile {
                    name: "battery-mobile".into(),
                    priority: 50,
                    match_fullscreen: None,
                    on_battery: Some(true),
                    match_classes: Vec::new(),
                    match_processes: Vec::new(),
                    power_profile: PowerProfile::PowerSaver,
                    sched_ext: SchedExt::ScxLavdPowersave,
                    gpu_perf: Some(GpuPerf::Low),
                    swappiness: None,
                    hypr_blur: None,
                    refresh_rate_cap: Some(60),
                },
                SchedulerProfile {
                    name: "ac-desktop-dev".into(),
                    priority: 0,
                    match_fullscreen: None,
                    on_battery: None,
                    match_classes: Vec::new(),
                    match_processes: Vec::new(),
                    power_profile: PowerProfile::Balanced,
                    sched_ext: SchedExt::ScxBpfland,
                    gpu_perf: Some(GpuPerf::Auto),
                    swappiness: None,
                    hypr_blur: Some(true),
                    refresh_rate_cap: None,
                },
            ],
        }
    }

    /// Validate profile definitions and bounds.
    pub fn validate(&self) -> NukaResult<()> {
        if self.schema_version == 0 {
            return Err(NukaError::ValidationFailed(
                "scheduler.toml schema_version must be >= 1".into(),
            ));
        }
        if self.profiles.is_empty() {
            return Err(NukaError::ValidationFailed(
                "scheduler.toml must define at least one profile".into(),
            ));
        }
        for p in &self.profiles {
            if p.name.trim().is_empty() {
                return Err(NukaError::ValidationFailed(
                    "scheduler profile name cannot be empty".into(),
                ));
            }
            if let Some(sw) = p.swappiness
                && sw > 200
            {
                return Err(NukaError::ValidationFailed(format!(
                    "profile '{}' swappiness {sw} exceeds 200",
                    p.name
                )));
            }
        }
        Ok(())
    }

    /// Load and validate a `scheduler.toml` file from disk.
    pub fn load(path: &Path) -> NukaResult<Self> {
        let raw = fs::read_to_string(path)?;
        let cfg: Self = toml::from_str(&raw)?;
        cfg.validate()?;
        Ok(cfg)
    }

    /// Load `scheduler.toml` if it exists, otherwise return [`Self::default_workstation`].
    pub fn load_or_default(path: &Path) -> NukaResult<Self> {
        if path.exists() {
            Self::load(path)
        } else {
            Ok(Self::default_workstation())
        }
    }

    /// Atomically serialize and save `scheduler.toml` to `path`.
    pub fn save(&self, path: &Path) -> NukaResult<()> {
        self.validate()?;
        let parent = path
            .parent()
            .filter(|p| !p.as_os_str().is_empty())
            .unwrap_or_else(|| Path::new("."));
        fs::create_dir_all(parent)?;
        let encoded = toml::to_string_pretty(self)
            .map_err(|e| NukaError::Codec(format!("encode scheduler.toml: {e}")))?;
        let mut tmp = NamedTempFile::new_in(parent)?;
        tmp.write_all(encoded.as_bytes())?;
        tmp.as_file().sync_all()?;
        tmp.persist(path)
            .map_err(|e| NukaError::Io(format!("persist scheduler.toml: {}", e.error)))?;
        Ok(())
    }
}

/// Canonical `~/.config/nuka/scheduler.toml` path.
#[must_use]
pub fn default_config_path() -> PathBuf {
    NukaPaths::standard().user_config_dir.join("scheduler.toml")
}

/// Canonical `$XDG_RUNTIME_DIR/nuka/schedd-state.json` path (read by Quickshell Control Center).
#[must_use]
pub fn default_state_path() -> PathBuf {
    NukaPaths::standard()
        .user_runtime_dir
        .join("schedd-state.json")
}

/// Case-insensitive `*` wildcard glob matcher (linear two-pointer, no backtracking blowup).
#[must_use]
pub fn glob_matches(pattern: &str, text: &str) -> bool {
    let p: Vec<u8> = pattern.to_ascii_lowercase().into_bytes();
    let t: Vec<u8> = text.to_ascii_lowercase().into_bytes();
    let (mut pi, mut ti) = (0usize, 0usize);
    let mut star_idx: Option<usize> = None;
    let mut match_idx = 0usize;

    while ti < t.len() {
        if pi < p.len() && (p[pi] == t[ti] || p[pi] == b'?') {
            pi += 1;
            ti += 1;
        } else if pi < p.len() && p[pi] == b'*' {
            star_idx = Some(pi);
            match_idx = ti;
            pi += 1;
        } else if let Some(si) = star_idx {
            pi = si + 1;
            match_idx += 1;
            ti = match_idx;
        } else {
            return false;
        }
    }
    while pi < p.len() && p[pi] == b'*' {
        pi += 1;
    }
    pi == p.len()
}

const fn default_schema_version() -> u32 {
    1
}

const fn default_enabled() -> bool {
    true
}

const fn default_debounce_ms() -> u64 {
    DEFAULT_DEBOUNCE_MS
}

#[cfg(test)]
mod tests {
    use tempfile::tempdir;

    use super::*;

    #[test]
    fn toml_round_trip_preserves_default_profiles() {
        let dir = tempdir().expect("tempdir");
        let path = dir.path().join("scheduler.toml");
        let original = SchedulerConfig::default_workstation();
        original.save(&path).expect("save toml");

        let loaded = SchedulerConfig::load(&path).expect("load toml");
        assert_eq!(loaded, original);
        assert_eq!(loaded.debounce_ms, 800);
        assert_eq!(loaded.profiles.len(), 4);
    }

    #[test]
    fn glob_matches_wildcards_case_insensitively() {
        assert!(glob_matches("steam_app_*", "steam_app_1091500"));
        assert!(glob_matches("zen*", "Zen-Browser"));
        assert!(glob_matches("godot*", "Godot_Engine"));
        assert!(!glob_matches("steam_app_*", "gamescope"));
        assert!(glob_matches("*llm*", "local-llm-runner"));
    }
}
