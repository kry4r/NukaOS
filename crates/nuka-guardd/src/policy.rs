use std::path::PathBuf;

use nuka_core::{NukaError, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

/// Core system packages that `PkgRemove` is unconditionally forbidden from uninstalling.
pub const PROTECTED_PACKAGES: &[&str] = &[
    "base",
    "linux",
    "linux-lts",
    "limine",
    "btrfs-progs",
    "systemd",
    "glibc",
    "pacman",
    "nuka-branding",
    "nuka-keyring",
];

/// Whitelisted systemd service unit names or prefixes controllable via `ServiceAction`.
const ALLOWED_EXACT_UNITS: &[&str] = &[
    "NetworkManager",
    "NetworkManager.service",
    "bluetooth",
    "bluetooth.service",
    "power-profiles-daemon",
    "power-profiles-daemon.service",
    "sddm",
    "sddm.service",
    "limine-snapper-sync",
    "limine-snapper-sync.service",
    "systemd-resolved",
    "systemd-resolved.service",
    "nftables",
    "nftables.service",
];

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(rename_all = "lowercase")]
pub enum ServiceOp {
    Start,
    Stop,
    Restart,
    Reload,
    Status,
}

impl ServiceOp {
    #[must_use]
    pub const fn as_str(self) -> &'static str {
        match self {
            Self::Start => "start",
            Self::Stop => "stop",
            Self::Restart => "restart",
            Self::Reload => "reload",
            Self::Status => "status",
        }
    }

    #[must_use]
    pub const fn is_mutating(self) -> bool {
        !matches!(self, Self::Status)
    }
}

/// Whitelisted privileged actions exposed by `nuka-guardd` (never exposes a raw shell).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(tag = "kind", rename_all = "kebab-case")]
pub enum GuardAction {
    SnapshotCreate { reason: String },
    SnapshotList,
    SnapshotScheduleRestore { snapshot_id: u64 },
    SyncSystemTheme { bundle_dir: PathBuf },
    ApplyProxyRuntime { staging_yaml: PathBuf },
    ServiceAction { unit: String, op: ServiceOp },
    PkgInstall { packages: Vec<String> },
    PkgRemove { packages: Vec<String> },
}

impl GuardAction {
    #[must_use]
    pub const fn action_name(&self) -> &'static str {
        match self {
            Self::SnapshotCreate { .. } => "SnapshotCreate",
            Self::SnapshotList => "SnapshotList",
            Self::SnapshotScheduleRestore { .. } => "SnapshotScheduleRestore",
            Self::SyncSystemTheme { .. } => "SyncSystemTheme",
            Self::ApplyProxyRuntime { .. } => "ApplyProxyRuntime",
            Self::ServiceAction { .. } => "ServiceAction",
            Self::PkgInstall { .. } => "PkgInstall",
            Self::PkgRemove { .. } => "PkgRemove",
        }
    }

    /// Whether a mandatory pre-flight Snapper snapshot must succeed before executing this action.
    #[must_use]
    pub const fn requires_pre_snapshot(&self) -> bool {
        matches!(
            self,
            Self::SyncSystemTheme { .. }
                | Self::PkgInstall { .. }
                | Self::PkgRemove { .. }
                | Self::ServiceAction {
                    op: ServiceOp::Start | ServiceOp::Stop | ServiceOp::Restart | ServiceOp::Reload,
                    ..
                }
        )
    }

    #[must_use]
    pub fn summary(&self) -> String {
        match self {
            Self::SnapshotCreate { reason } => format!("snapshot: {reason}"),
            Self::SnapshotList => "list snapper snapshots".into(),
            Self::SnapshotScheduleRestore { snapshot_id } => {
                format!("schedule restore snapshot #{snapshot_id}")
            }
            Self::SyncSystemTheme { bundle_dir } => {
                format!("sync SDDM/Limine theme from {}", bundle_dir.display())
            }
            Self::ApplyProxyRuntime { staging_yaml } => {
                format!("preflight & apply proxy yaml {}", staging_yaml.display())
            }
            Self::ServiceAction { unit, op } => format!("systemctl {} {unit}", op.as_str()),
            Self::PkgInstall { packages } => format!("pacman -S {}", packages.join(" ")),
            Self::PkgRemove { packages } => format!("pacman -Rns {}", packages.join(" ")),
        }
    }
}

/// Validate Arch package name against `^[a-z0-9@._+-]+$`.
pub fn validate_package_name(name: &str) -> NukaResult<()> {
    let trimmed = name.trim();
    if trimmed.is_empty() || trimmed.len() > 96 || trimmed.starts_with('-') {
        return Err(NukaError::ValidationFailed(format!(
            "invalid package name '{name}'"
        )));
    }
    if !trimmed.bytes().all(|b| {
        b.is_ascii_lowercase()
            || b.is_ascii_digit()
            || matches!(b, b'@' | b'.' | b'_' | b'+' | b'-')
    }) {
        return Err(NukaError::ValidationFailed(format!(
            "package name '{name}' contains disallowed characters"
        )));
    }
    Ok(())
}

/// Validate a service unit against the explicit `nuka-guardd` service whitelist.
pub fn validate_service_unit(unit: &str) -> NukaResult<()> {
    let trimmed = unit.trim();
    if trimmed.is_empty()
        || trimmed.contains('/')
        || trimmed.contains("..")
        || trimmed.contains(char::is_whitespace)
    {
        return Err(NukaError::PermissionDenied(format!(
            "invalid service unit '{unit}'"
        )));
    }
    let is_nuka = trimmed.starts_with("nuka-")
        && trimmed
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'-' | b'_' | b'.' | b'@'));
    let is_whitelisted = ALLOWED_EXACT_UNITS.contains(&trimmed);
    if !is_nuka && !is_whitelisted {
        return Err(NukaError::PermissionDenied(format!(
            "service '{unit}' is outside nuka-guardd whitelist"
        )));
    }
    Ok(())
}

/// Enforce all policy guardrails BEFORE taking locks or executing privileged operations.
pub fn validate_action(action: &GuardAction) -> NukaResult<()> {
    match action {
        GuardAction::SnapshotCreate { reason } => {
            if reason.trim().is_empty() || reason.contains('\n') {
                return Err(NukaError::ValidationFailed(
                    "snapshot reason must be a non-empty single line".into(),
                ));
            }
        }
        GuardAction::SnapshotList => {}
        GuardAction::SnapshotScheduleRestore { snapshot_id } => {
            if *snapshot_id == 0 {
                return Err(NukaError::ValidationFailed(
                    "snapshot_id must be > 0".into(),
                ));
            }
        }
        GuardAction::SyncSystemTheme { bundle_dir } => {
            if bundle_dir.as_os_str().is_empty() {
                return Err(NukaError::ValidationFailed(
                    "bundle_dir cannot be empty".into(),
                ));
            }
        }
        GuardAction::ApplyProxyRuntime { staging_yaml } => {
            if staging_yaml.as_os_str().is_empty() {
                return Err(NukaError::ValidationFailed(
                    "staging_yaml cannot be empty".into(),
                ));
            }
        }
        GuardAction::ServiceAction { unit, .. } => validate_service_unit(unit)?,
        GuardAction::PkgInstall { packages } => {
            if packages.is_empty() {
                return Err(NukaError::ValidationFailed(
                    "PkgInstall requires at least one package".into(),
                ));
            }
            for p in packages {
                validate_package_name(p)?;
            }
        }
        GuardAction::PkgRemove { packages } => {
            if packages.is_empty() {
                return Err(NukaError::ValidationFailed(
                    "PkgRemove requires at least one package".into(),
                ));
            }
            for p in packages {
                validate_package_name(p)?;
                if PROTECTED_PACKAGES.contains(&p.as_str()) {
                    return Err(NukaError::PermissionDenied(format!(
                        "refusing to remove protected core package '{p}'"
                    )));
                }
            }
        }
    }
    Ok(())
}
