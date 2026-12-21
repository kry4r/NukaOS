use std::path::PathBuf;

use nuka_core::{NukaError, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

/// Three-level human-in-the-loop risk classification enforced across `nuka-mcp` and `nuka-guardd`.
#[derive(
    Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize, JsonSchema,
)]
#[serde(rename_all = "kebab-case")]
pub enum RiskTier {
    Tier0ReadOnly,
    Tier1UserMutate,
    Tier2Privileged,
}

impl RiskTier {
    #[must_use]
    pub const fn as_str(self) -> &'static str {
        match self {
            Self::Tier0ReadOnly => "tier0-read-only",
            Self::Tier1UserMutate => "tier1-user-mutate",
            Self::Tier2Privileged => "tier2-privileged",
        }
    }

    #[must_use]
    pub const fn requires_approval(self) -> bool {
        !matches!(self, Self::Tier0ReadOnly)
    }
}

/// Structured approval card payload passed to `nuka-approval-ui` or a test prompter.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct ApprovalRequest {
    pub request_id: String,
    pub tier: RiskTier,
    pub actor: String,
    pub action_name: String,
    pub summary: String,
    pub diff_preview: Option<String>,
    pub requires_pre_snapshot: bool,
    pub timeout_secs: u64,
}

impl ApprovalRequest {
    #[must_use]
    pub fn for_action(
        request_id: impl Into<String>,
        actor: impl Into<String>,
        action: &GuardAction,
        diff_preview: Option<String>,
    ) -> Self {
        Self {
            request_id: request_id.into(),
            tier: classify_action(action),
            actor: actor.into(),
            action_name: action.action_name().to_owned(),
            summary: action.summary(),
            diff_preview,
            requires_pre_snapshot: action.requires_pre_snapshot(),
            timeout_secs: 60,
        }
    }
}

/// Human decision returned by an [`ApprovalPrompter`].
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
#[serde(tag = "decision", rename_all = "kebab-case")]
pub enum ApprovalDecision {
    Approved { nonce: String, approved_by: String },
    Denied { reason: String },
    TimedOut,
}

impl ApprovalDecision {
    #[must_use]
    pub const fn is_approved(&self) -> bool {
        matches!(self, Self::Approved { .. })
    }
}

/// Pluggable human-in-the-loop approval prompter (UI overlay on Linux, mock in tests).
pub trait ApprovalPrompter {
    fn prompt(&self, request: &ApprovalRequest) -> NukaResult<ApprovalDecision>;
}

/// Deterministic mock prompter for unit and integration tests.
#[derive(Debug, Clone)]
pub struct MockApprovalPrompter {
    decision: ApprovalDecision,
}

impl MockApprovalPrompter {
    #[must_use]
    pub fn new(decision: ApprovalDecision) -> Self {
        Self { decision }
    }

    #[must_use]
    pub fn always_approve() -> Self {
        Self::new(ApprovalDecision::Approved {
            nonce: "mock-nonce-0001".into(),
            approved_by: "mock-user".into(),
        })
    }

    #[must_use]
    pub fn always_deny(reason: impl Into<String>) -> Self {
        Self::new(ApprovalDecision::Denied {
            reason: reason.into(),
        })
    }

    #[must_use]
    pub fn always_timeout() -> Self {
        Self::new(ApprovalDecision::TimedOut)
    }
}

impl ApprovalPrompter for MockApprovalPrompter {
    fn prompt(&self, request: &ApprovalRequest) -> NukaResult<ApprovalDecision> {
        if !request.tier.requires_approval() {
            return Ok(ApprovalDecision::Approved {
                nonce: "tier0-auto".into(),
                approved_by: "policy-tier0".into(),
            });
        }
        Ok(self.decision.clone())
    }
}

/// Production approval prompter invoking `nuka-approval-ui --request-json <json>` on Linux.
#[derive(Debug, Clone)]
pub struct UiApprovalPrompter {
    pub binary: PathBuf,
}

impl Default for UiApprovalPrompter {
    fn default() -> Self {
        Self {
            binary: PathBuf::from("nuka-approval-ui"),
        }
    }
}

impl ApprovalPrompter for UiApprovalPrompter {
    fn prompt(&self, request: &ApprovalRequest) -> NukaResult<ApprovalDecision> {
        if !request.tier.requires_approval() {
            return Ok(ApprovalDecision::Approved {
                nonce: "tier0-auto".into(),
                approved_by: "policy-tier0".into(),
            });
        }

        #[cfg(target_os = "linux")]
        {
            // Map ApprovalRequest to `nuka-approval-ui`'s exact JSON contract so users always
            // see the real action, diff, guard, and Tier-2 auth requirement (never demo placeholders).
            let tier_str = match request.tier {
                RiskTier::Tier0ReadOnly => "tier0",
                RiskTier::Tier1UserMutate => "tier1",
                RiskTier::Tier2Privileged => "tier2",
            };
            let ui_payload = serde_json::json!({
                "request_id": request.request_id,
                "tier": tier_str,
                "source": request.actor,
                "action": request.summary,
                "action_name": request.action_name,
                "guard": if request.requires_pre_snapshot {
                    "Snapper pre-snapshot + Limine sync"
                } else {
                    "Audit log + policy guard"
                },
                "diff": request.diff_preview.clone().unwrap_or_default(),
                "require_auth": request.tier == RiskTier::Tier2Privileged,
                "timeout_secs": request.timeout_secs,
            });
            let payload = serde_json::to_string(&ui_payload)?;
            let out = std::process::Command::new(&self.binary)
                .arg("--request-json")
                .arg(payload)
                .output()
                .map_err(|e| {
                    NukaError::DaemonUnavailable(format!(
                        "failed to launch {}: {e}",
                        self.binary.display()
                    ))
                })?;

            let stdout = String::from_utf8_lossy(&out.stdout);
            for line in stdout.lines().rev() {
                let trimmed = line.trim();
                if !trimmed.starts_with('{') {
                    continue;
                }
                if let Ok(decision) = serde_json::from_str::<ApprovalDecision>(trimmed) {
                    return Ok(decision);
                }
                if let Ok(val) = serde_json::from_str::<serde_json::Value>(trimmed)
                    && let Some(approved) = val.get("approved").and_then(serde_json::Value::as_bool)
                {
                    if approved {
                        let nonce = val
                            .get("nonce")
                            .and_then(serde_json::Value::as_str)
                            .filter(|s| !s.is_empty())
                            .unwrap_or(&request.request_id)
                            .to_owned();
                        return Ok(ApprovalDecision::Approved {
                            nonce,
                            approved_by: "nuka-approval-ui".into(),
                        });
                    }
                    let reason = val
                        .get("reason")
                        .and_then(serde_json::Value::as_str)
                        .unwrap_or("approval rejected by user");
                    if reason.eq_ignore_ascii_case("timeout")
                        || val
                            .get("timed_out")
                            .and_then(serde_json::Value::as_bool)
                            .unwrap_or(false)
                    {
                        return Ok(ApprovalDecision::TimedOut);
                    }
                    return Ok(ApprovalDecision::Denied {
                        reason: reason.to_owned(),
                    });
                }
            }
            let stderr = String::from_utf8_lossy(&out.stderr).trim().to_owned();
            Ok(ApprovalDecision::Denied {
                reason: if stderr.is_empty() {
                    "approval UI returned no valid decision payload".into()
                } else {
                    stderr
                },
            })
        }

        #[cfg(not(target_os = "linux"))]
        {
            Err(NukaError::DaemonUnavailable(format!(
                "UI approval overlay '{}' requires a Linux Wayland session",
                self.binary.display()
            )))
        }
    }
}

/// Classify a [`GuardAction`] into its mandatory [`RiskTier`].
#[must_use]
pub const fn classify_action(action: &GuardAction) -> RiskTier {
    match action {
        GuardAction::SnapshotList
        | GuardAction::ServiceAction {
            op: ServiceOp::Status,
            ..
        } => RiskTier::Tier0ReadOnly,
        GuardAction::SnapshotCreate { .. } => RiskTier::Tier1UserMutate,
        GuardAction::SnapshotScheduleRestore { .. }
        | GuardAction::SyncSystemTheme { .. }
        | GuardAction::ApplyProxyRuntime { .. }
        | GuardAction::ServiceAction {
            op: ServiceOp::Start | ServiceOp::Stop | ServiceOp::Restart | ServiceOp::Reload,
            ..
        }
        | GuardAction::PkgInstall { .. }
        | GuardAction::PkgRemove { .. }
        | GuardAction::SystemUpdate => RiskTier::Tier2Privileged,
    }
}

/// Core system packages that `PkgRemove` is unconditionally forbidden from uninstalling.
pub const PROTECTED_PACKAGES: &[&str] = &[
    "base",
    "linux",
    "linux-lts",
    "linux-cachyos",
    "limine",
    "mkinitcpio",
    "snapper",
    "btrfs-progs",
    "systemd",
    "polkit",
    "dbus",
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
    "systemd-oomd",
    "systemd-oomd.service",
    "systemd-timesyncd",
    "systemd-timesyncd.service",
    "avahi-daemon",
    "avahi-daemon.service",
    "cups",
    "cups.socket",
    "cups.service",
    "bolt",
    "bolt.service",
    "docker",
    "docker.service",
    "fwupd",
    "fwupd.service",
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
    SystemUpdate,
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
            Self::SystemUpdate => "SystemUpdate",
        }
    }

    /// Canonical Polkit action ID matching `/usr/share/polkit-1/actions/org.nukaos.guard.policy`.
    #[must_use]
    pub const fn polkit_action_id(&self) -> &'static str {
        match self {
            Self::SnapshotList => "org.nukaos.guard.snapshot-list",
            Self::SnapshotCreate { .. } => "org.nukaos.guard.snapshot-create",
            Self::SnapshotScheduleRestore { .. } => "org.nukaos.guard.snapshot-restore",
            Self::SyncSystemTheme { .. } => "org.nukaos.guard.sync-system-theme",
            Self::ApplyProxyRuntime { .. } => "org.nukaos.guard.apply-proxy-runtime",
            Self::ServiceAction { .. } => "org.nukaos.guard.service-manage",
            Self::PkgInstall { .. } | Self::PkgRemove { .. } => "org.nukaos.guard.pkg-manage",
            Self::SystemUpdate => "org.nukaos.guard.system-update",
        }
    }

    /// Whether a mandatory pre-flight Snapper snapshot must succeed before executing this action.
    #[must_use]
    pub const fn requires_pre_snapshot(&self) -> bool {
        matches!(
            self,
            Self::PkgInstall { .. }
                | Self::PkgRemove { .. }
                | Self::SystemUpdate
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
            Self::SystemUpdate => "pacman -Syu (guarded system update)".into(),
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
        GuardAction::SnapshotList | GuardAction::SystemUpdate => {}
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
                let trimmed = p.trim();
                if PROTECTED_PACKAGES.contains(&trimmed) {
                    return Err(NukaError::PermissionDenied(format!(
                        "refusing to remove protected core package '{trimmed}'"
                    )));
                }
            }
        }
    }
    Ok(())
}
