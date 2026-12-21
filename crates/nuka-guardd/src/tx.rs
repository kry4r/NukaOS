use std::fs::{self, OpenOptions};
use std::io::Write;
use std::path::{Path, PathBuf};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

use nuka_core::{AuditRecord, AuditStatus, NukaError, NukaResult};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};

use crate::policy::{
    ApprovalDecision, ApprovalPrompter, ApprovalRequest, GuardAction, ServiceOp, classify_action,
    validate_action,
};

pub const DEFAULT_LOCK_PATH: &str = "/run/nuka-guard/tx.lock";
pub const DEFAULT_AUDIT_LOG: &str = "/var/log/nuka/ai-audit.jsonl";

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct SnapshotEntry {
    pub id: u64,
    pub description: String,
}

#[derive(Debug, Clone)]
pub struct GuardConfig {
    pub lock_path: PathBuf,
    pub audit_log_path: PathBuf,
    pub lock_timeout: Duration,
}

impl Default for GuardConfig {
    fn default() -> Self {
        Self {
            lock_path: PathBuf::from(DEFAULT_LOCK_PATH),
            audit_log_path: PathBuf::from(DEFAULT_AUDIT_LOG),
            lock_timeout: Duration::from_secs(15),
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, JsonSchema)]
pub struct GuardOutcome {
    pub tx_id: String,
    pub action: String,
    pub dry_run: bool,
    pub pre_snapshot: Option<u64>,
    pub detail: String,
    pub audit_written: bool,
}

/// RAII exclusive transaction lock backed by atomic `create_new` lock file (`/run/nuka-guard/tx.lock`).
pub struct TxLockGuard {
    path: PathBuf,
}

impl TxLockGuard {
    pub fn acquire(path: &Path, holder: &str, timeout: Duration) -> NukaResult<Self> {
        if let Some(parent) = path.parent()
            && !parent.as_os_str().is_empty()
        {
            fs::create_dir_all(parent)?;
        }
        let deadline = Instant::now() + timeout;
        let my_pid = std::process::id();
        loop {
            match OpenOptions::new().write(true).create_new(true).open(path) {
                Ok(mut f) => {
                    let _ = writeln!(f, "{holder}");
                    let _ = writeln!(f, "pid={my_pid}");
                    return Ok(Self {
                        path: path.to_path_buf(),
                    });
                }
                Err(err) if err.kind() == std::io::ErrorKind::AlreadyExists => {
                    // Reclaim stale lock files left behind after SIGKILL / panic=abort when PID is dead.
                    if is_stale_lock_file(path) {
                        let _ = fs::remove_file(path);
                        continue;
                    }
                    if Instant::now() >= deadline {
                        let current = fs::read_to_string(path)
                            .ok()
                            .and_then(|s| s.lines().next().map(str::trim).map(str::to_owned))
                            .filter(|s| !s.is_empty())
                            .unwrap_or_else(|| "unknown".into());
                        return Err(NukaError::BusyLock(current));
                    }
                    std::thread::sleep(Duration::from_millis(25));
                }
                Err(err) => return Err(NukaError::Io(format!("acquire tx.lock: {err}"))),
            }
        }
    }
}

fn is_stale_lock_file(path: &Path) -> bool {
    #[cfg(target_os = "linux")]
    {
        let Ok(raw) = fs::read_to_string(path) else {
            return false;
        };
        if let Some(pid_line) = raw.lines().find(|l| l.starts_with("pid="))
            && let Ok(pid) = pid_line.trim_start_matches("pid=").trim().parse::<u32>()
            && pid > 0
            && !Path::new(&format!("/proc/{pid}")).exists()
        {
            return true;
        }
        false
    }
    #[cfg(not(target_os = "linux"))]
    {
        let _ = path;
        false
    }
}

impl Drop for TxLockGuard {
    fn drop(&mut self) {
        let _ = fs::remove_file(&self.path);
    }
}

/// Privileged execution backend abstracted for cross-platform testing and real Arch Linux execution.
pub trait GuardBackend {
    fn create_snapshot(&self, actor: &str, reason: &str) -> NukaResult<u64>;
    fn list_snapshots(&self) -> NukaResult<Vec<SnapshotEntry>>;
    fn schedule_restore(&self, snapshot_id: u64) -> NukaResult<String>;
    fn sync_system_theme(&self, bundle_dir: &Path) -> NukaResult<String>;
    fn apply_proxy_runtime(&self, staging_yaml: &Path) -> NukaResult<String>;
    fn service_action(&self, unit: &str, op: ServiceOp) -> NukaResult<String>;
    fn pkg_install(&self, packages: &[String]) -> NukaResult<String>;
    fn pkg_remove(&self, packages: &[String]) -> NukaResult<String>;
    fn system_update(&self) -> NukaResult<String>;
}

/// Real Arch Linux backend invoking `snapper`, `limine-snapper-sync`, `mihomo -t`, `systemctl`, and `pacman`.
#[derive(Debug, Default, Clone, Copy)]
pub struct LinuxGuardBackend;

impl LinuxGuardBackend {
    fn run_cmd(prog: &str, args: &[&str]) -> NukaResult<String> {
        let out = std::process::Command::new(prog)
            .args(args)
            .output()
            .map_err(|e| NukaError::Io(format!("spawn {prog}: {e}")))?;
        let stdout = String::from_utf8_lossy(&out.stdout).trim().to_owned();
        let stderr = String::from_utf8_lossy(&out.stderr).trim().to_owned();
        if !out.status.success() {
            return Err(NukaError::Io(format!("{prog} failed: {stderr} {stdout}")));
        }
        Ok(stdout)
    }
}

impl GuardBackend for LinuxGuardBackend {
    fn create_snapshot(&self, actor: &str, reason: &str) -> NukaResult<u64> {
        let safe_actor: String = actor
            .chars()
            .filter(|c| c.is_ascii_alphanumeric() || matches!(c, '.' | '_' | ':' | '-'))
            .take(64)
            .collect();
        let safe_actor = if safe_actor.is_empty() {
            "unknown"
        } else {
            safe_actor.as_str()
        };
        let userdata = format!("important=yes,actor={safe_actor}");
        let desc_arg = format!("--description={reason}");
        let raw = Self::run_cmd(
            "snapper",
            &[
                "create",
                "--print-number",
                &desc_arg,
                "--userdata",
                &userdata,
            ],
        )
        .map_err(|e| NukaError::SnapshotGuardAborted(e.to_string()))?;
        let _ = Self::run_cmd("limine-snapper-sync", &[]);
        raw.trim().parse::<u64>().map_err(|_| {
            NukaError::SnapshotGuardAborted(format!("unexpected snapper output '{raw}'"))
        })
    }

    fn list_snapshots(&self) -> NukaResult<Vec<SnapshotEntry>> {
        let raw = Self::run_cmd(
            "snapper",
            &["--csvout", "list", "--columns", "number,description"],
        )?;
        let mut entries = Vec::new();
        for line in raw.lines().skip(1) {
            if let Some((num, desc)) = line.split_once(',')
                && let Ok(id) = num.trim().parse::<u64>()
            {
                entries.push(SnapshotEntry {
                    id,
                    description: desc.trim().to_owned(),
                });
            }
        }
        Ok(entries)
    }

    fn schedule_restore(&self, snapshot_id: u64) -> NukaResult<String> {
        let id_str = snapshot_id.to_string();
        Self::run_cmd("limine-snapper-restore", &[&id_str])
    }

    fn sync_system_theme(&self, bundle_dir: &Path) -> NukaResult<String> {
        let dir_meta = fs::symlink_metadata(bundle_dir).map_err(|e| {
            NukaError::NotFound(format!("bundle_dir '{}': {e}", bundle_dir.display()))
        })?;
        if dir_meta.file_type().is_symlink() || !dir_meta.is_dir() {
            return Err(NukaError::PermissionDenied(format!(
                "bundle_dir '{}' must be a regular directory (no symlinks)",
                bundle_dir.display()
            )));
        }
        let sddm_src = bundle_dir.join("sddm-theme.conf.user");
        let src_meta = fs::symlink_metadata(&sddm_src)
            .map_err(|e| NukaError::NotFound(format!("missing sddm-theme.conf.user: {e}")))?;
        if src_meta.file_type().is_symlink() || !src_meta.is_file() {
            return Err(NukaError::PermissionDenied(
                "sddm-theme.conf.user must be a regular file (no symlinks)".into(),
            ));
        }
        let bytes = fs::read(&sddm_src)?;
        validate_sddm_theme_override(&bytes)?;
        write_system_file_atomic(
            Path::new("/usr/share/sddm/themes/nuka/theme.conf.user"),
            &bytes,
            0o644,
            None,
        )?;
        let limine_helper = "/usr/lib/nuka/nuka-sync-limine-theme";
        if Path::new(limine_helper).is_file() {
            Self::run_cmd(limine_helper, &[])?;
        }
        Ok(format!("synced theme bundle from {}", bundle_dir.display()))
    }

    fn apply_proxy_runtime(&self, staging_yaml: &Path) -> NukaResult<String> {
        let meta = fs::symlink_metadata(staging_yaml).map_err(|e| {
            NukaError::NotFound(format!("staging_yaml '{}': {e}", staging_yaml.display()))
        })?;
        if meta.file_type().is_symlink() || !meta.is_file() {
            return Err(NukaError::PermissionDenied(
                "staging_yaml must be a regular file (no symlinks)".into(),
            ));
        }
        let staging_str = staging_yaml.display().to_string();
        Self::run_cmd(
            "mihomo",
            &["-t", "-d", "/var/lib/nuka-proxy", "-f", &staging_str],
        )?;
        let live = Path::new("/etc/nuka/proxy/runtime.yaml");
        if let Ok(prev_bytes) = fs::read(live) {
            let _ = write_system_file_atomic(
                Path::new("/etc/nuka/proxy/runtime.yaml.bak"),
                &prev_bytes,
                0o640,
                Some("root:nuka-proxy"),
            );
        }
        let bytes = fs::read(staging_yaml)?;
        write_system_file_atomic(live, &bytes, 0o640, Some("root:nuka-proxy"))?;
        Ok("validated and applied /etc/nuka/proxy/runtime.yaml".into())
    }

    fn service_action(&self, unit: &str, op: ServiceOp) -> NukaResult<String> {
        let trimmed = unit.trim();
        if op == ServiceOp::Status {
            let out = std::process::Command::new("systemctl")
                .args(["status", trimmed])
                .output()
                .map_err(|e| NukaError::Io(format!("spawn systemctl: {e}")))?;
            let stdout = String::from_utf8_lossy(&out.stdout).trim().to_owned();
            // `systemctl status` returns exit code 3 for an inactive/stopped service, which is normal.
            if out.status.success() || out.status.code() == Some(3) {
                return Ok(stdout);
            }
            let stderr = String::from_utf8_lossy(&out.stderr).trim().to_owned();
            return Err(NukaError::Io(format!(
                "systemctl status failed: {stderr} {stdout}"
            )));
        }
        Self::run_cmd("systemctl", &[op.as_str(), trimmed])
    }

    fn pkg_install(&self, packages: &[String]) -> NukaResult<String> {
        // Sync pacman DBs once on fresh installs lacking the [nuka] database, without partial-upgrading existing hosts.
        if !Path::new("/var/lib/pacman/sync/nuka.db").is_file() {
            let _ = Self::run_cmd("pacman", &["-Sy", "--noconfirm"]);
        }
        let mut args = vec!["-S", "--needed", "--noconfirm"];
        args.extend(packages.iter().map(|s| s.trim()));
        Self::run_cmd("pacman", &args)
    }

    fn pkg_remove(&self, packages: &[String]) -> NukaResult<String> {
        let mut args = vec!["-Rns", "--noconfirm"];
        args.extend(packages.iter().map(|s| s.trim()));
        Self::run_cmd("pacman", &args)
    }

    fn system_update(&self) -> NukaResult<String> {
        Self::run_cmd("pacman", &["-Syu", "--needed", "--noconfirm"])
    }
}

fn validate_sddm_theme_override(bytes: &[u8]) -> NukaResult<()> {
    const ALLOWED_KEYS: &[&str] = &[
        "Mode",
        "BgStart",
        "BgMid",
        "BgEnd",
        "Surface0",
        "Surface1",
        "GoldPrimary",
        "GoldHigh",
        "TextPrimary",
        "TextMuted",
        "RadiusLg",
        "PanelOpacity",
        "Background",
        "LogoDark",
        "LogoLight",
        "FontFamily",
    ];
    if bytes.is_empty() || bytes.len() > 8192 {
        return Err(NukaError::ValidationFailed(
            "sddm-theme.conf.user size must be 1..=8192 bytes".into(),
        ));
    }
    let text = std::str::from_utf8(bytes).map_err(|_| {
        NukaError::ValidationFailed("sddm-theme.conf.user must be valid UTF-8".into())
    })?;
    for raw_line in text.lines() {
        let line = raw_line.trim();
        if line.is_empty() || line.starts_with('#') || line == "[General]" {
            continue;
        }
        let Some((key, val)) = line.split_once('=') else {
            return Err(NukaError::ValidationFailed(format!(
                "invalid line in sddm-theme.conf.user: '{line}'"
            )));
        };
        if !ALLOWED_KEYS.contains(&key.trim()) || val.contains("..") {
            return Err(NukaError::ValidationFailed(format!(
                "disallowed key or value in sddm-theme.conf.user: '{key}'"
            )));
        }
    }
    Ok(())
}

fn write_system_file_atomic(
    dest: &Path,
    bytes: &[u8],
    mode: u32,
    owner: Option<&str>,
) -> NukaResult<()> {
    let parent = dest
        .parent()
        .filter(|p| !p.as_os_str().is_empty())
        .unwrap_or_else(|| Path::new("."));
    fs::create_dir_all(parent)?;
    let tmp_path = dest.with_extension(format!("nuka-tmp-{}", std::process::id()));
    let _ = fs::remove_file(&tmp_path);

    let write_res: std::io::Result<()> = (|| {
        #[cfg(unix)]
        let mut file = {
            use std::os::unix::fs::{OpenOptionsExt, PermissionsExt};
            let f = fs::OpenOptions::new()
                .write(true)
                .create_new(true)
                .mode(mode)
                .open(&tmp_path)?;
            f.set_permissions(fs::Permissions::from_mode(mode))?;
            f
        };
        #[cfg(not(unix))]
        let mut file = {
            let _ = mode;
            fs::OpenOptions::new()
                .write(true)
                .create_new(true)
                .open(&tmp_path)?
        };
        file.write_all(bytes)?;
        file.sync_all()?;
        Ok(())
    })();

    if let Err(err) = write_res {
        let _ = fs::remove_file(&tmp_path);
        return Err(err.into());
    }

    #[cfg(unix)]
    if let Some(owner_spec) = owner {
        let _ = std::process::Command::new("chown")
            .arg(owner_spec)
            .arg(&tmp_path)
            .status();
    }
    #[cfg(not(unix))]
    let _ = owner;

    if let Err(err) = fs::rename(&tmp_path, dest) {
        let _ = fs::remove_file(&tmp_path);
        return Err(err.into());
    }
    Ok(())
}

/// Execute a guarded privileged transaction with lock, policy validation, mandatory pre-snapshot,
/// backend execution, and immutable JSONL audit logging.
pub fn execute_transaction(
    cfg: &GuardConfig,
    backend: &dyn GuardBackend,
    actor: &str,
    uid: u32,
    action: &GuardAction,
    dry_run: bool,
) -> NukaResult<GuardOutcome> {
    execute_transaction_inner(cfg, backend, None, actor, uid, action, dry_run)
}

/// Execute a guarded transaction enforcing tiered human-in-the-loop approval via `prompter`
/// for `Tier1UserMutate` and `Tier2Privileged` actions before acquiring locks or snapshots.
pub fn execute_transaction_with_approval(
    cfg: &GuardConfig,
    backend: &dyn GuardBackend,
    prompter: &dyn ApprovalPrompter,
    actor: &str,
    uid: u32,
    action: &GuardAction,
    dry_run: bool,
) -> NukaResult<GuardOutcome> {
    execute_transaction_inner(cfg, backend, Some(prompter), actor, uid, action, dry_run)
}

fn execute_transaction_inner(
    cfg: &GuardConfig,
    backend: &dyn GuardBackend,
    prompter: Option<&dyn ApprovalPrompter>,
    actor: &str,
    uid: u32,
    action: &GuardAction,
    dry_run: bool,
) -> NukaResult<GuardOutcome> {
    let started = Instant::now();
    let tx_id = generate_tx_id();
    let action_name = action.action_name();
    let tier = classify_action(action);

    if let Err(err) = validate_action(action) {
        let _ = record_audit(
            &cfg.audit_log_path,
            &tx_id,
            actor,
            uid,
            action_name,
            None,
            format!("DENIED: {err}"),
            AuditStatus::Denied,
            started,
        );
        return Err(err);
    }

    if dry_run {
        return Ok(GuardOutcome {
            tx_id,
            action: action_name.to_owned(),
            dry_run: true,
            pre_snapshot: None,
            detail: format!(
                "[dry-run] allowed: {} (tier={}, pre_snapshot_required={})",
                action.summary(),
                tier.as_str(),
                action.requires_pre_snapshot()
            ),
            audit_written: false,
        });
    }

    if let Some(prompter) = prompter
        && tier.requires_approval()
    {
        enforce_approval(cfg, prompter, &tx_id, actor, uid, action, started)?;
    }

    let _lock = TxLockGuard::acquire(&cfg.lock_path, actor, cfg.lock_timeout)?;

    let pre_snapshot = if action.requires_pre_snapshot() {
        match backend.create_snapshot(actor, &format!("pre-{action_name}: {}", action.summary())) {
            Ok(snap_id) => Some(snap_id),
            Err(err) => {
                let abort = NukaError::SnapshotGuardAborted(err.to_string());
                let _ = record_audit(
                    &cfg.audit_log_path,
                    &tx_id,
                    actor,
                    uid,
                    action_name,
                    None,
                    format!("ABORTED: {abort}"),
                    AuditStatus::Failed,
                    started,
                );
                return Err(abort);
            }
        }
    } else {
        None
    };

    match dispatch_action(backend, actor, action) {
        Ok(detail) => {
            let audit_written = record_audit(
                &cfg.audit_log_path,
                &tx_id,
                actor,
                uid,
                action_name,
                pre_snapshot,
                action.summary(),
                AuditStatus::Ok,
                started,
            )
            .is_ok();
            Ok(GuardOutcome {
                tx_id,
                action: action_name.to_owned(),
                dry_run: false,
                pre_snapshot,
                detail,
                audit_written,
            })
        }
        Err(err) => {
            let _ = record_audit(
                &cfg.audit_log_path,
                &tx_id,
                actor,
                uid,
                action_name,
                pre_snapshot,
                format!("FAILED: {err}"),
                AuditStatus::Failed,
                started,
            );
            Err(err)
        }
    }
}

fn enforce_approval(
    cfg: &GuardConfig,
    prompter: &dyn ApprovalPrompter,
    tx_id: &str,
    actor: &str,
    uid: u32,
    action: &GuardAction,
    started: Instant,
) -> NukaResult<()> {
    let action_name = action.action_name();
    let tier = classify_action(action);
    let req = ApprovalRequest::for_action(tx_id, actor, action, None);
    match prompter.prompt(&req)? {
        ApprovalDecision::Approved { .. } => Ok(()),
        ApprovalDecision::Denied { reason } => {
            let err = NukaError::PermissionDenied(format!(
                "user denied {action_name} ({}): {reason}",
                tier.as_str()
            ));
            let _ = record_audit(
                &cfg.audit_log_path,
                tx_id,
                actor,
                uid,
                action_name,
                None,
                format!("USER_DENIED: {reason}"),
                AuditStatus::Denied,
                started,
            );
            Err(err)
        }
        ApprovalDecision::TimedOut => {
            let err = NukaError::PermissionDenied(format!(
                "approval timed out for {action_name} ({})",
                tier.as_str()
            ));
            let _ = record_audit(
                &cfg.audit_log_path,
                tx_id,
                actor,
                uid,
                action_name,
                None,
                "USER_APPROVAL_TIMEOUT".into(),
                AuditStatus::Denied,
                started,
            );
            Err(err)
        }
    }
}

fn dispatch_action(
    backend: &dyn GuardBackend,
    actor: &str,
    action: &GuardAction,
) -> NukaResult<String> {
    match action {
        GuardAction::SnapshotCreate { reason } => backend
            .create_snapshot(actor, reason)
            .map(|id| format!("created snapshot #{id}")),
        GuardAction::SnapshotList => backend
            .list_snapshots()
            .and_then(|list| Ok(serde_json::to_string(&list)?)),
        GuardAction::SnapshotScheduleRestore { snapshot_id } => {
            backend.schedule_restore(*snapshot_id)
        }
        GuardAction::SyncSystemTheme { bundle_dir } => backend.sync_system_theme(bundle_dir),
        GuardAction::ApplyProxyRuntime { staging_yaml } => {
            backend.apply_proxy_runtime(staging_yaml)
        }
        GuardAction::ServiceAction { unit, op } => backend.service_action(unit, *op),
        GuardAction::PkgInstall { packages } => backend.pkg_install(packages),
        GuardAction::PkgRemove { packages } => backend.pkg_remove(packages),
        GuardAction::SystemUpdate => backend.system_update(),
    }
}

#[allow(clippy::too_many_arguments)]
fn record_audit(
    log_path: &Path,
    tx_id: &str,
    actor: &str,
    uid: u32,
    action_name: &str,
    pre_snapshot: Option<u64>,
    diff_summary: String,
    status: AuditStatus,
    started: Instant,
) -> NukaResult<()> {
    append_audit(
        log_path,
        &AuditRecord {
            ts: iso_timestamp(),
            tx_id: tx_id.to_owned(),
            actor: actor.to_owned(),
            uid,
            action: action_name.to_owned(),
            pre_snapshot,
            diff_summary,
            status,
            duration_ms: elapsed_ms(started),
        },
    )
}

fn append_audit(log_path: &Path, record: &AuditRecord) -> NukaResult<()> {
    if let Some(parent) = log_path.parent() {
        fs::create_dir_all(parent)?;
    }
    let mut f = OpenOptions::new()
        .create(true)
        .append(true)
        .open(log_path)?;
    writeln!(f, "{}", record.to_jsonl_line()?)?;
    Ok(())
}

fn generate_tx_id() -> String {
    let nanos = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_or(0, |d| d.as_nanos());
    format!("tx_{:x}", nanos & 0xFFFF_FFFF_FFFF)
}

fn iso_timestamp() -> String {
    let secs = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_or(0, |d| d.as_secs());
    format!("unix:{secs}")
}

fn elapsed_ms(started: Instant) -> u64 {
    u64::try_from(started.elapsed().as_millis()).unwrap_or(u64::MAX)
}

#[cfg(test)]
mod tests {
    use std::cell::Cell;

    use tempfile::tempdir;

    use super::*;

    struct MockBackend {
        fail_snapshot: bool,
        snapshots_created: Cell<u64>,
    }

    impl GuardBackend for MockBackend {
        fn create_snapshot(&self, _actor: &str, _reason: &str) -> NukaResult<u64> {
            if self.fail_snapshot {
                return Err(NukaError::Io("snapper offline".into()));
            }
            let next = self.snapshots_created.get() + 1;
            self.snapshots_created.set(next);
            Ok(next)
        }
        fn list_snapshots(&self) -> NukaResult<Vec<SnapshotEntry>> {
            Ok(vec![SnapshotEntry {
                id: 1,
                description: "baseline".into(),
            }])
        }
        fn schedule_restore(&self, id: u64) -> NukaResult<String> {
            Ok(format!("restored #{id}"))
        }
        fn sync_system_theme(&self, _b: &Path) -> NukaResult<String> {
            Ok("synced".into())
        }
        fn apply_proxy_runtime(&self, _s: &Path) -> NukaResult<String> {
            Ok("applied".into())
        }
        fn service_action(&self, unit: &str, op: ServiceOp) -> NukaResult<String> {
            Ok(format!("{} {unit}", op.as_str()))
        }
        fn pkg_install(&self, pkgs: &[String]) -> NukaResult<String> {
            Ok(format!("installed {}", pkgs.join(",")))
        }
        fn pkg_remove(&self, pkgs: &[String]) -> NukaResult<String> {
            Ok(format!("removed {}", pkgs.join(",")))
        }
        fn system_update(&self) -> NukaResult<String> {
            Ok("system upgraded".into())
        }
    }

    #[test]
    fn enforces_protected_packages_whitelist_pre_snapshot_and_audit_log() {
        let dir = tempdir().expect("tempdir");
        let cfg = GuardConfig {
            lock_path: dir.path().join("tx.lock"),
            audit_log_path: dir.path().join("ai-audit.jsonl"),
            lock_timeout: Duration::from_millis(80),
        };
        let backend = MockBackend {
            fail_snapshot: false,
            snapshots_created: Cell::new(0),
        };

        // Protected package removal must be denied
        let denied = execute_transaction(
            &cfg,
            &backend,
            "nuka-mcp:test",
            1000,
            &GuardAction::PkgRemove {
                packages: vec!["limine".into()],
            },
            false,
        )
        .expect_err("must refuse protected pkg");
        assert!(matches!(denied, NukaError::PermissionDenied(_)));

        // Non-whitelisted service must be denied
        let denied_svc = execute_transaction(
            &cfg,
            &backend,
            "nuka-mcp:test",
            1000,
            &GuardAction::ServiceAction {
                unit: "sshd.service".into(),
                op: ServiceOp::Restart,
            },
            false,
        )
        .expect_err("must refuse sshd");
        assert!(matches!(denied_svc, NukaError::PermissionDenied(_)));

        // Valid package install creates pre-snapshot #1 and logs audit JSONL
        let ok = execute_transaction(
            &cfg,
            &backend,
            "nuka-mcp:claude",
            1000,
            &GuardAction::PkgInstall {
                packages: vec!["ripgrep".into()],
            },
            false,
        )
        .expect("install ok");
        assert_eq!(ok.pre_snapshot, Some(1));
        assert!(ok.audit_written);

        let log = fs::read_to_string(&cfg.audit_log_path).expect("read audit");
        assert_eq!(log.lines().count(), 3);
    }

    #[test]
    fn aborts_mutating_write_when_pre_snapshot_fails_and_enforces_lock() {
        let dir = tempdir().expect("tempdir");
        let cfg = GuardConfig {
            lock_path: dir.path().join("tx.lock"),
            audit_log_path: dir.path().join("ai-audit.jsonl"),
            lock_timeout: Duration::from_millis(60),
        };
        let broken_snap = MockBackend {
            fail_snapshot: true,
            snapshots_created: Cell::new(0),
        };

        let err = execute_transaction(
            &cfg,
            &broken_snap,
            "nuka-mcp:codex",
            1000,
            &GuardAction::PkgInstall {
                packages: vec!["fd".into()],
            },
            false,
        )
        .expect_err("must abort on snapshot failure");
        assert!(matches!(err, NukaError::SnapshotGuardAborted(_)));

        // Lock contention must return BusyLock
        let _held = TxLockGuard::acquire(&cfg.lock_path, "other-tx", Duration::from_millis(20))
            .expect("hold lock");
        let busy = TxLockGuard::acquire(&cfg.lock_path, "me", Duration::from_millis(60))
            .err()
            .expect("must detect busy lock");
        assert!(matches!(busy, NukaError::BusyLock(holder) if holder == "other-tx"));
    }

    #[test]
    fn classifies_risk_tiers_and_enforces_human_in_the_loop_approval() {
        use crate::policy::{MockApprovalPrompter, RiskTier};

        assert_eq!(
            classify_action(&GuardAction::SnapshotList),
            RiskTier::Tier0ReadOnly
        );
        assert_eq!(
            classify_action(&GuardAction::ServiceAction {
                unit: "NetworkManager".into(),
                op: ServiceOp::Status,
            }),
            RiskTier::Tier0ReadOnly
        );
        assert_eq!(
            classify_action(&GuardAction::SnapshotCreate {
                reason: "manual".into(),
            }),
            RiskTier::Tier1UserMutate
        );
        assert_eq!(
            classify_action(&GuardAction::PkgInstall {
                packages: vec!["ripgrep".into()],
            }),
            RiskTier::Tier2Privileged
        );
        assert_eq!(
            classify_action(&GuardAction::ServiceAction {
                unit: "NetworkManager".into(),
                op: ServiceOp::Restart,
            }),
            RiskTier::Tier2Privileged
        );

        let dir = tempdir().expect("tempdir");
        let cfg = GuardConfig {
            lock_path: dir.path().join("tx.lock"),
            audit_log_path: dir.path().join("ai-audit.jsonl"),
            lock_timeout: Duration::from_millis(60),
        };
        let backend = MockBackend {
            fail_snapshot: false,
            snapshots_created: Cell::new(0),
        };

        // Tier 0 read-only succeeds even with an always-deny prompter
        let deny_prompter = MockApprovalPrompter::always_deny("nope");
        let list_ok = execute_transaction_with_approval(
            &cfg,
            &backend,
            &deny_prompter,
            "nuka-mcp:orca",
            1000,
            &GuardAction::SnapshotList,
            false,
        )
        .expect("tier 0 auto-approved");
        assert!(list_ok.detail.contains("baseline"));

        // Tier 2 denied by user must fail before creating a snapshot
        let denied = execute_transaction_with_approval(
            &cfg,
            &backend,
            &deny_prompter,
            "nuka-mcp:orca",
            1000,
            &GuardAction::PkgInstall {
                packages: vec!["ripgrep".into()],
            },
            false,
        )
        .expect_err("must reject denied tier 2");
        assert!(matches!(denied, NukaError::PermissionDenied(_)));
        assert_eq!(backend.snapshots_created.get(), 0);

        // Timeout also denies cleanly
        let timeout_prompter = MockApprovalPrompter::always_timeout();
        let timed_out = execute_transaction_with_approval(
            &cfg,
            &backend,
            &timeout_prompter,
            "nuka-mcp:orca",
            1000,
            &GuardAction::SnapshotCreate {
                reason: "checkpoint".into(),
            },
            false,
        )
        .expect_err("must reject timed out tier 1");
        assert!(matches!(timed_out, NukaError::PermissionDenied(_)));

        // Approved Tier 2 executes snapshot + action
        let approve_prompter = MockApprovalPrompter::always_approve();
        let ok = execute_transaction_with_approval(
            &cfg,
            &backend,
            &approve_prompter,
            "nuka-mcp:orca",
            1000,
            &GuardAction::PkgInstall {
                packages: vec!["ripgrep".into()],
            },
            false,
        )
        .expect("approved tier 2 executes");
        assert_eq!(ok.pre_snapshot, Some(1));
        assert_eq!(backend.snapshots_created.get(), 1);
    }
}
